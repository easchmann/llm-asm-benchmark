/*
 * void sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 elements of a (64-bit signed longs)
 * into ascending order, in place. n is a positive multiple of 8.
 *
 * Each group of 8 is sorted using a fixed 19-comparator sorting network.
 * Each comparator (i,j) enforces a[i] <= a[j] via branchless min/max
 * using cmovg/cmovl.
 */

        .text
        .globl sort8
        .type sort8,@function

sort8:
        /* rdi = n, rsi = a */
        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r8, %r8                /* r8 = group start index (in elements) */

.Lgroup_loop:
        cmpq    %rdi, %r8
        jge     .Ldone

        leaq    (%rsi,%r8,8), %r9       /* r9 = &a[r8] */

        /* load 8 elements */
        movq    0(%r9),  %rax
        movq    8(%r9),  %rbx
        movq    16(%r9), %rcx
        movq    24(%r9), %rdx
        movq    32(%r9), %r10
        movq    40(%r9), %r11
        movq    48(%r9), %r12
        movq    56(%r9), %r13

        /* registers: v0=rax v1=rbx v2=rcx v3=rdx v4=r10 v5=r11 v6=r12 v7=r13
         * scratch available: r14, r15
         *
         * comparator(va, vb): if va > vb swap (so va<=vb afterward)
         * implemented as:
         *   mov r14, va
         *   cmp vb, va        ; compare va, vb
         *   cmovg r15, vb     ; r15 = (va>vb) ? vb : va  -> actually do directly:
         * We implement with two temps:
         *   tmp_min = va
         *   tmp_max = vb
         *   if (tmp_min > tmp_max) swap
         * Using cmovg/cmovl on the two values themselves:
         *   mov r14, va
         *   mov r15, vb
         *   cmp r15, r14        ; flags = r14 - r15 (va - vb)
         *   cmovg r14, vb       -- wrong direction, do carefully below per pair.
         */

        /* --- (0,1) --- */
        movq    %rax, %r14
        movq    %rbx, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rax      /* if rax>rbx(old vb), rax = old vb */
        cmovg   %r14, %rbx      /* if rax(old)>rbx, rbx = old rax */

        /* --- (2,3) --- */
        movq    %rcx, %r14
        movq    %rdx, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rcx
        cmovg   %r14, %rdx

        /* --- (4,5) --- */
        movq    %r10, %r14
        movq    %r11, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %r10
        cmovg   %r14, %r11

        /* --- (6,7) --- */
        movq    %r12, %r14
        movq    %r13, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %r12
        cmovg   %r14, %r13

        /* --- (0,2) --- */
        movq    %rax, %r14
        movq    %rcx, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rax
        cmovg   %r14, %rcx

        /* --- (1,3) --- */
        movq    %rbx, %r14
        movq    %rdx, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rbx
        cmovg   %r14, %rdx

        /* --- (4,6) --- */
        movq    %r10, %r14
        movq    %r12, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %r10
        cmovg   %r14, %r12

        /* --- (5,7) --- */
        movq    %r11, %r14
        movq    %r13, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %r11
        cmovg   %r14, %r13

        /* --- (1,2) --- */
        movq    %rbx, %r14
        movq    %rcx, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rbx
        cmovg   %r14, %rcx

        /* --- (5,6) --- */
        movq    %r11, %r14
        movq    %r12, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %r11
        cmovg   %r14, %r12

        /* --- (0,4) --- */
        movq    %rax, %r14
        movq    %r10, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rax
        cmovg   %r14, %r10

        /* --- (3,7) --- */
        movq    %rdx, %r14
        movq    %r13, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rdx
        cmovg   %r14, %r13

        /* --- (1,5) --- */
        movq    %rbx, %r14
        movq    %r11, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rbx
        cmovg   %r14, %r11

        /* --- (2,6) --- */
        movq    %rcx, %r14
        movq    %r12, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rcx
        cmovg   %r14, %r12

        /* --- (1,4) --- */
        movq    %rbx, %r14
        movq    %r10, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rbx
        cmovg   %r14, %r10

        /* --- (3,6) --- */
        movq    %rdx, %r14
        movq    %r12, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rdx
        cmovg   %r14, %r12

        /* --- (2,4) --- */
        movq    %rcx, %r14
        movq    %r10, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rcx
        cmovg   %r14, %r10

        /* --- (3,5) --- */
        movq    %rdx, %r14
        movq    %r11, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rdx
        cmovg   %r14, %r11

        /* --- (3,4) --- */
        movq    %rdx, %r14
        movq    %r10, %r15
        cmpq    %r15, %r14
        cmovg   %r15, %rdx
        cmovg   %r14, %r10

        /* store results back */
        movq    %rax, 0(%r9)
        movq    %rbx, 8(%r9)
        movq    %rcx, 16(%r9)
        movq    %rdx, 24(%r9)
        movq    %r10, 32(%r9)
        movq    %r11, 40(%r9)
        movq    %r12, 48(%r9)
        movq    %r13, 56(%r9)

        addq    $8, %r8
        jmp     .Lgroup_loop

.Ldone:
        ret

        .size sort8, .-sort8
