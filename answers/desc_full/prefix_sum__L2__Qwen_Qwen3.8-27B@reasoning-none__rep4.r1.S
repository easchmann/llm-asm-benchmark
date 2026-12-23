	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # System V AMD64:
    #   %rdi = n
    #   %rsi = a (const long *)
    #   %rdx = out (long *)

    # Use caller-saved registers only where possible, but since we're in a loop,
    # we need to be careful. Let's use a simple scalar approach with minimal register usage.
    #
    # We'll use:
    #   %rdi = n (will be decremented as counter)
    #   %rsi = a pointer
    #   %rdx = out pointer
    #   %rax = running sum
    #
    # All of these are caller-saved, so no need to save/restore.
    # But wait, %rdi is being used as the counter, and we modify it. That's fine since
    # it's caller-saved. However, we need to make sure we don't clobber other registers
    # that the caller expects to be preserved. Since we only use %rdi, %rsi, %rdx, %rax,
    # and all are caller-saved, we're fine.

    # Actually, let's double-check: in the System V ABI, the first three integer arguments
    # are in %rdi, %rsi, %rdx. These are caller-saved. %rax is also caller-saved.
    # So we can freely use them without saving.

    xorq    %rax, %rax        # running sum = 0

.Lprefix_loop:
    testq   %rdi, %rdi        # if n == 0, we're done
    jz      .Lprefix_done

    movq    (%rsi), %rbx      # load a[i] -- wait, %rbx is callee-saved!
    # We should not clobber %rbx without saving it. Let's use a different approach.
    # Instead, let's use %rcx or another caller-saved register.

    # Let me reconsider. We need to load a value, add to running sum, store.
    # Let's use %rcx as a temporary.

    # Restart with proper register usage:
    #   %rdi = counter (n)
    #   %rsi = a pointer
    #   %rdx = out pointer
    #   %rax = running sum
    #   %rcx = temporary for loaded value

    # We already have %rax = 0. Let's proceed.

    # Wait, I made a mistake above. Let me write this cleanly from scratch.

    # void prefix_sum(long n, const long *a, long *out)
    # %rdi = n, %rsi = a, %rdx = out
    # All are caller-saved. Use %rax for running sum, %rcx for temp.

    # Check if n == 0
    testq   %rdi, %rdi
    jz      .Lprefix_done

    xorq    %rax, %rax        # running sum = 0

.Lprefix_loop:
    movq    (%rsi), %rcx      # load a[i]
    addq    %rcx, %rax        # running sum += a[i]
    movq    %rax, (%rdx)      # out[i] = running sum
    addq    $8, %rsi          # a pointer += 8
    addq    $8, %rdx          # out pointer += 8
    decq    %rdi              # n--
    jne     .Lprefix_loop

.Lprefix_done:
    ret

	.size prefix_sum, .-prefix_sum
