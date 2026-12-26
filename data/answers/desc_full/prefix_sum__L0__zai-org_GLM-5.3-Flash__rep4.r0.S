    .text

    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    /*
     * void prefix_sum(long n, const long *a, long *out)
     *
     * System V AMD64 calling convention:
     *   %rdi = n        (number of elements, n >= 1)
     *   %rsi = a        (source array, n x 64-bit)
     *   %rdx = out      (destination array, n x 64-bit)
     *
     * Accumulator s lives in %rax.
     * Loop index i lives in %rcx.
     *
     * Since this is memory that we own (out is caller-provided storage
     * for this call), a plain scalar loop with fully-scaled addressing
     * is used; the two memory references per iteration micro-fuse and
     * the loop runs at roughly one element per cycle on modern cores.
     */

    xorq    %rax, %rax          /* s = 0                */
    xorq    %rcx, %rcx          /* i = 0                */

.Lpv_loop:
    cmpq    %rdi, %rcx
    jge     .Lpv_done

    addq    (%rsi,%rcx,8), %rax /* s += a[i]            */
    movq    %rax, (%rdx,%rcx,8) /* out[i] = s           */

    incq    %rcx
    jmp     .Lpv_loop

.Lpv_done:
    ret

    .size prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
