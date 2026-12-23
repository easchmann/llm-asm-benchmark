/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 *   rdi = n,  rsi = data,  rdx = nbins,  rcx = hist   (System V AMD64)
 *
 * Count occurrences of each value in data; data[i] is in [0, nbins-1].
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* callee-saved registers used by the unrolled loop */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8              /* r8  = n                */
        movq    %rdx, %r9              /* r9  = nbins            */
        movq    %rcx, %rdi             /* rdi = hist             */

        /* ----------------------------------------------------------
         * 1) hist[0 .. nbins-1] = 0
         *    32 bytes per store where possible, scalar for the tail
         * ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax             /* i = 0                   */
        movq    %r9, %r10
        andq    $-4, %r10              /* nbins & ~3              */
        testq   %r10, %r10
        jz      .Lzero_tail

        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%rdi,%rax,8)   /* 4 counts at once        */
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lzero_vec

.Lzero_tail:
        cmpq    %r9, %rax
        jge     .Lzero_done
        movq    $0, (%rdi,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

.Lzero_done:

        /* ----------------------------------------------------------
         * 2) nbins == 1  ->  every data element is 0  ->  hist[0] = n
         * ---------------------------------------------------------- */
        cmpq    $1, %r9
        jne     .Lcount
        movq    %r8, (%rdi)
        jmp     .Ldone

.Lcount:
        movq    %r8, %rdx              /* rdx = remaining elements */
        testq   %rdx, %rdx
        jz      .Ldone

        /* ----------------------------------------------------------
         * 3) main loop: 8 elements per iteration
         *    load the 8 values first, then perform the 8 independent
         *    increments so the memory ops can overlap freely
         * ---------------------------------------------------------- */
        .p2align 4
.Lmain8:
        cmpq    $8, %rdx
        jb      .Ltail

        movq    (%rsi),    %r10
        movq    8(%rsi),   %r11
        movq    16(%rsi),  %r12
        movq    24(%rsi),  %r13
        movq    32(%rsi),  %r14
        movq    40(%rsi),  %r15
        movq    48(%rsi),  %rbx
        movq    56(%rsi),  %rbp

        addq    $1, (%rdi,%r10,8)
        addq    $1, (%rdi,%r11,8)
        addq    $1, (%rdi,%r12,8)
        addq    $1, (%rdi,%r13,8)
        addq    $1, (%rdi,%r14,8)
        addq    $1, (%rdi,%r15,8)
        addq    $1, (%rdi,%rbx,8)
        addq    $1, (%rdi,%rbp,8)

        addq    $64, %rsi
        subq    $8, %rdx
        jmp     .Lmain8

        /* ----------------------------------------------------------
         * 4) tail: fewer than 8 elements left
         * ---------------------------------------------------------- */
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rsi), %r10
        addq    $1, (%rdi,%r10,8)
        addq    $8, %rsi
        decq    %rdx
        jnz     .Ltail_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   histogram, .-histogram

        .section        .note.GNU-stack,"",@progbits
