/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI arguments:
 *   rdi = n
 *   rsi = a   (const long *)
 *   rdx = out (long *)
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i]  for 0 <= i < n.
 * All arithmetic is native 64-bit two's complement addition ("long").
 *
 * No stack frame is used and no callee-saved register is touched, so the
 * function simply returns with `ret`.  No external function is called.
 *
 * Layout of the loops:
 *   - the running sum is kept in %rax; every element is added exactly once
 *     (the carries form a chain of 1-cycle integer adds), so the loop is
 *     limited by the load/store path, which matches it element per cycle.
 *   - the main loop consumes 4 elements per iteration with the pointers
 *     advanced only once per iteration (less loop overhead).
 *   - a short scalar tail handles the remaining 1..3 elements.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Lret                 /* nothing to do when n <= 0 (contract: n >= 1) */

        xorq    %rax, %rax            /* running sum (carry) */
        movq    %rdi, %rcx            /* remaining elements */

        cmpq    $4, %rcx
        jb      .Ltail                /* n < 4: go straight to the tail loop */

        .p2align 4
.Lchunk:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    8(%rsi), %rax
        movq    %rax, 8(%rdx)
        addq    16(%rsi), %rax
        movq    %rax, 16(%rdx)
        addq    24(%rsi), %rax
        movq    %rax, 24(%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lchunk

        testq   %rcx, %rcx
        je      .Lret

.Ltail:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Ltail

.Lret:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack, "", @progbits
