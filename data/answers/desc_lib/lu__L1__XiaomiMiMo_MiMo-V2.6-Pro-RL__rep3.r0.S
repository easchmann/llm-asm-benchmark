/*
 * long lu(long n, double *A, long *ipiv)
 *
 * x86-64 System V:  n -> %rdi,  A -> %rsi,  ipiv -> %rdx,  result -> %rax
 *
 * In-place LU factorisation with partial pivoting.
 * A is an n x n matrix, row-major: element (i,j) is A[i*n + j].
 * ipiv[0..n-1] receives the pivot row indices, returns info.
 *
 * Registers used:
 *   %rbx  = ipiv base            %rbp = 8*n  (row stride in bytes)
 *   %r12  = info                 %r13 = k
 *   %r14  = n                    %r15 = A base
 *   %xmm5 = |x| mask, %xmm6 = 0.0
 * everything else is scratch across the whole function (no calls are made).
 */

        .text
        .p2align 4
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* n                      */
        movq    %rsi, %r15              /* A                      */
        movq    %rdx, %rbx              /* ipiv                   */
        xorl    %r12d, %r12d            /* info = 0               */
        xorl    %r13d, %r13d            /* k = 0                  */
        movq    %r14, %rbp
        shlq    $3, %rbp                /* rbp = 8*n  (row step)  */
        movabsq $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm5
        vpunpcklqdq %xmm5, %xmm5, %xmm5 /* |x| mask, both lanes   */

        cmpq    $1, %r14
        jl      .Lreturn                /* nothing to do (n < 1)  */

        .p2align 4
.Lk_loop:
        movq    %rbp, %r8
        imulq   %r13, %r8
        addq    %r15, %r8               /* r8 = &A[k][0]          */

        /* ---------------- pivot search: argmax |A[i][k]|, i >= k -------------- */
        movq    %r13, %rdi              /* p = k                  */
        leaq    (%r8,%r13,8), %rsi      /* rsi = &A[i][k]         */
        vmovsd  (%rsi), %xmm1
        vandpd  %xmm5, %xmm1, %xmm1     /* best = |A[k][k]|       */
        leaq    1(%r13), %rcx           /* i = k+1                */
        .p2align 4
.Lpivot_loop:
        cmpq    %r14, %rcx
        jge     .Lpivot_done
        addq    %rbp, %rsi              /* next row, same column  */
        vmovsd  (%rsi), %xmm0
        vandpd  %xmm5, %xmm0, %xmm0
        vucomisd %xmm1, %xmm0           /* |A[i][k]| ? best       */
        jbe     .Lpivot_next            /* not strictly greater   */
        vmovapd %xmm0, %xmm1
        movq    %rcx, %rdi
.Lpivot_next:
        incq    %rcx
        jmp     .Lpivot_loop
.Lpivot_done:
        movq    %rdi, (%rbx,%r13,8)     /* ipiv[k] = p            */

        /* ---------------- test A[p][k] != 0 ---------------- */
        movq    %rbp, %rax
        imulq   %rdi, %rax
        addq    %r15, %rax              /* rax = &A[p][0]         */
        vmovsd  (%rax,%r13,8), %xmm0    /* A[p][k]                */
        vxorps  %xmm6, %xmm6, %xmm6
        vucomisd %xmm6, %xmm0
        jp      .Lpivot_nz              /* NaN counts as non-zero */
        je      .Lpivot_z

        /* ---------------- swap rows k and p (all n columns) ---------------- */
.Lpivot_nz:
        cmpq    %r13, %rdi
        je      .Lswap_done             /* p == k: nothing to do  */
        movq    %r8, %rsi               /* &A[k][0]               */
        movq    %rax, %rdx              /* &A[p][0]               */
        movq    %r14, %rcx
        .p2align 4
.Lswap4:
        cmpq    $4, %rcx
        jl      .Lswap1
        vmovupd (%rsi), %ymm0
        vmovupd (%rdx), %ymm1
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm0, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     .Lswap4
.Lswap1:
        testq   %rcx, %rcx
        jz      .Lswap_done
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdx), %xmm1
        vmovsd  %xmm1, (%rsi)
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jmp     .Lswap1
.Lswap_done:

        /* ---------------- A[i][k] /= A[k][k], i = k+1..n-1 ---------------- */
        leaq    (%r8,%r13,8), %rsi      /* &A[k][k]               */
        vmovsd  (%rsi), %xmm1           /* pivot (after swap)     */
        addq    %rbp, %rsi              /* &A[k+1][k]             */
        leaq    1(%r13), %rcx
        .p2align 4
.Ldiv_loop:
        cmpq    %r14, %rcx
        jge     .Lupdate
        vmovsd  (%rsi), %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0     /* xmm0 = xmm0 / xmm1     */
        vmovsd  %xmm0, (%rsi)
        addq    %rbp, %rsi
        incq    %rcx
        jmp     .Ldiv_loop

        /* ---------------- zero pivot: record info once ---------------- */
.Lpivot_z:
        testq   %r12, %r12
        jnz     .Lupdate
        leaq    1(%r13), %r12           /* info = k+1             */

        /* ---------------- trailing update ----------------
         * m = n - k - 1 trailing columns/rows
         * r10 = &A[i][k] (i starts at k+1), r11 = &A[k][k+1]
         */
.Lupdate:
        movq    %r14, %rcx
        subq    %r13, %rcx
        decq    %rcx                    /* m = n-k-1              */
        jle     .Lk_next
        leaq    (%r8,%r13,8), %r10
        addq    %rbp, %r10              /* r10 = &A[k+1][k]       */
        leaq    8(%r8,%r13,8), %r11     /* r11 = &A[k][k+1]       */
        leaq    1(%r13), %rdi           /* i = k+1                */
        .p2align 4
.Lup_i:
        cmpq    %r14, %rdi
        jge     .Lk_next
        vbroadcastsd (%r10), %ymm1      /* mult = A[i][k]         */
        leaq    8(%r10), %rsi           /* &A[i][k+1]             */
        movq    %r11, %rax              /* &A[k][k+1]             */
        movq    %rcx, %rdx              /* columns left           */
        .p2align 4
.Lup_j4:
        cmpq    $4, %rdx
        jl      .Lup_j1
        vmovupd (%rsi), %ymm0           /* A[i][j..j+3]           */
        vmovupd (%rax), %ymm2           /* A[k][j..j+3]           */
        vmulpd  %ymm1, %ymm2, %ymm2     /* mult * A[k][j..]       */
        vsubpd  %ymm2, %ymm0, %ymm0     /* A[i][..] - product     */
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rax
        subq    $4, %rdx
        jmp     .Lup_j4
.Lup_j1:
        testq   %rdx, %rdx
        jz      .Lup_i_next
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rax
        decq    %rdx
        jmp     .Lup_j1
.Lup_i_next:
        addq    %rbp, %r10              /* next row of A[i][k]    */
        incq    %rdi
        jmp     .Lup_i

        /* ---------------- next column ---------------- */
.Lk_next:
        incq    %r13
        cmpq    %r14, %r13
        jl      .Lk_loop

.Lreturn:
        movq    %r12, %rax              /* return info            */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
