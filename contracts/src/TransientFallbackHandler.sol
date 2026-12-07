// SPDX-License-Identifier: MIT

pragma solidity ^0.8.30;

import {SlotDerivation} from "@openzeppelin-contracts-5.7.0/utils/SlotDerivation.sol";
import {TransientSlot} from "@openzeppelin-contracts-5.7.0/utils/TransientSlot.sol";

import {IFallbackHandler} from "./interfaces/IFallbackHandler.sol";

/// @title TransientFallbackHandler
/// @author Anoma Foundation, 2026
/// @notice A base contract for handling fallbacks by transiently registering a magic number together with the calling
/// function's selector.
/// @dev This contract provides the `_handleFallback` function that is used inside the `fallback()` function.
/// The fallback answers a call or a static call of a registered selector with its magic number as `bytes4`, which the
/// callbacks of these standards require:
/// * ERC-721: Non-Fungible Token Standard (https://eips.ethereum.org/EIPS/eip-721)
/// * ERC-1155: Multi Token Standard (https://eips.ethereum.org/EIPS/eip-1155)
/// A registration lasts until the chain transaction ends, so the later calls of the same chain transaction get the
/// same answer.
/// @custom:security-contact security@anoma.foundation
contract TransientFallbackHandler is IFallbackHandler {
    using SlotDerivation for *;
    using TransientSlot for bytes32;
    using TransientSlot for TransientSlot.Bytes32Slot;

    /// @notice The magic number referring to unregistered fallbacks.
    bytes4 internal constant _UNREGISTERED = bytes4(0);

    /// @notice The ERC-7201 storage slot of the transient mapping between callback selectors and magic numbers.
    /// @custom:storage-location erc7201:anoma.transient.selectorsToMagicNumbers
    bytes32 private immutable _SELECTORS_TO_MAGIC_NUMBERS_TRANSIENT_STORAGE_SLOT =
        "anoma.transient.selectorsToMagicNumbers".erc7201Slot();

    /// @notice Thrown if the selector of a calling function is not registered.
    /// @param selector The selector of the calling function.
    error UnregisteredSelector(bytes4 selector);

    /// @notice Thrown if the call is not coming from this contract.
    /// @param nonSelfCaller The caller that is not `address(this)`.
    error NonSelfCallNotAllowed(address nonSelfCaller);

    /// @inheritdoc IFallbackHandler
    fallback(bytes calldata) // solhint-disable-line payable-fallback
        external
        override
        returns (bytes memory magicNumber)
    {
        magicNumber = abi.encode(_handleFallback(msg.sig));
    }

    /// @inheritdoc IFallbackHandler
    /// @dev This method requires the inheriting contract to be the function caller. Every caller gets the magic number,
    /// by a call or a static call, until the chain transaction ends. Do not register a selector whose answer grants
    /// authority, such as ERC-1271 `isValidSignature`.
    function registerSelector(bytes4 selector, bytes4 magicNumber) external virtual override {
        require(msg.sender == address(this), NonSelfCallNotAllowed({nonSelfCaller: msg.sender}));
        _registerSelector({selector: selector, magicNumber: magicNumber});
    }

    /// @inheritdoc IFallbackHandler
    function lookupMagicNumber(bytes4 selector) external view override returns (bytes4 magicNumber) {
        // NOTE: `_registerSelector` stores a `bytes4` in the slot, so the cast loses no bytes.
        // forge-lint: disable-next-item(unsafe-typecast)
        magicNumber = bytes4(
            _SELECTORS_TO_MAGIC_NUMBERS_TRANSIENT_STORAGE_SLOT.deriveMapping(bytes32(selector)).asBytes32().tload()
        );
    }

    /// @notice An internal method registering a magic number for a callback function selector.
    /// @param selector The selector of the callback function.
    /// @param magicNumber The magic number to be registered for the callback function selector.
    function _registerSelector(bytes4 selector, bytes4 magicNumber) internal {
        _SELECTORS_TO_MAGIC_NUMBERS_TRANSIENT_STORAGE_SLOT.deriveMapping(bytes32(selector))
            .asBytes32()
            .tstore(bytes32(magicNumber));
    }

    /// @notice Handles callbacks to adaptively support ERC standards.
    /// @dev Emits no event, because a static call cannot emit one.
    /// @param selector The function selector of the callback function.
    /// @return magicNumber The magic number registered for the function selector triggering the fallback.
    function _handleFallback(bytes4 selector) internal view returns (bytes4 magicNumber) {
        // NOTE: `_registerSelector` stores a `bytes4` in the slot, so the cast loses no bytes.
        // forge-lint: disable-next-item(unsafe-typecast)
        magicNumber = bytes4(
            _SELECTORS_TO_MAGIC_NUMBERS_TRANSIENT_STORAGE_SLOT.deriveMapping(bytes32(selector)).asBytes32().tload()
        );

        require(magicNumber != _UNREGISTERED, UnregisteredSelector({selector: selector}));
    }
}
