	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # System V AMD64 ABI:
    #   %rdi = n
    #   %rsi = a (const long *)
    #   %rdx = out (long *)
    #
    # All used registers are caller-saved, so no need to save/restore.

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
