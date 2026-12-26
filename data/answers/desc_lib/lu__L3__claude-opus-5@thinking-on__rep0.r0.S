/* LU factorisation with partial pivoting, in place.
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n, rsi = A, rdx = ipiv, result in rax
 *
 * A is n x n, row-major: element (i,j) at A[i*n+j].
 * Returns k+1 for the first column k whose pivot magnitude was zero,
 * or 0 if every column had a non-zero pivot.
 */

        .section .rodata
        .align  32
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %r9d, %r9d                /* r9  = return value (0) */
        xorl    %r8d, %r8d                /* r8  = k                */
        leaq    0(,%rdi,8), %r10          /* r10 = row stride bytes */
        vmovapd .Labsmask(%rip), %xmm5    /* absolute-value mask    */

/* ---------------------------------------------------------------- */
.Lkloop:
        cmpq    %rdi, %r8
        jge     .Ldone

        movq    %r8, %rax
        imulq   %r10, %rax
        addq    %rsi, %rax                /* &A[k*n]      */
        movq    %rax, %r11                /* row k base   */
        leaq    (%rax,%r8,8), %rcx        /* &A[k*n + k]  */

        /* ---- find pivot row: max |A[i*n+k]|, i = k..n-1 ---- */
        movq    %r8, %rbx                 /* p = k                */
        vmovsd  (%rcx), %xmm0
        vandpd  %xmm5, %xmm0, %xmm0       /* best = |A[k][k]|     */
        movq    %r8, %r12                 /* i                    */
        movq    %rcx, %r13                /* &A[i*n+k]            */
.Lpivloop:
        incq    %r12
        cmpq    %rdi, %r12
        jge     .Lpivdone
        addq    %r10, %r13
        vmovsd  (%r13), %xmm1
        vandpd  %xmm5, %xmm1, %xmm1
        vcomisd %xmm0, %xmm1              /* |A[i][k]| vs best    */
        jbe     .Lpivloop                 /* (NaN -> skip too)    */
        vmovapd %xmm1, %xmm0
        movq    %r12, %rbx
        jmp     .Lpivloop
.Lpivdone:
        movq    %rbx, (%rdx,%r8,8)        /* ipiv[k] = p          */

        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0             /* best vs 0.0          */
        jp      .Lnonzero                 /* NaN -> treat as != 0 */
        jne     .Lnonzero

        /* ---- zero column: record first occurrence, skip work ---- */
        testq   %r9, %r9
        jnz     .Lnextk
        leaq    1(%r8), %r9
        jmp     .Lnextk

/* ---------------------------------------------------------------- */
.Lnonzero:
        /* ---- swap rows k and p over the full row length ---- */
        cmpq    %r8, %rbx
        je      .Lnoswap
        movq    %rbx, %rax
        imulq   %r10, %rax
        addq    %rsi, %rax                /* &A[p*n]              */
        xorl    %r12d, %r12d
.Lswap:
        vmovsd  (%r11,%r12,8), %xmm2
        vmovsd  (%rax,%r12,8), %xmm3
        vmovsd  %xmm3, (%r11,%r12,8)
        vmovsd  %xmm2, (%rax,%r12,8)
        incq    %r12
        cmpq    %rdi, %r12
        jl      .Lswap
.Lnoswap:

        vmovsd  (%rcx), %xmm0             /* d = A[k][k] (pivot)  */

        leaq    1(%r8), %r12              /* i = k+1              */
        cmpq    %rdi, %r12
        jge     .Lnextk

        movq    %rcx, %r13
        addq    %r10, %r13                /* &A[i*n+k]            */
        leaq    8(%rcx), %r14             /* &A[k*n+k+1]          */
        movq    %rdi, %r15
        subq    %r12, %r15                /* m = n-k-1 columns    */

/* ---- for each row below k: scale, then rank-1 update ---- */
.Lirowloop:
        vmovsd  (%r13), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1       /* f = A[i][k] / d      */
        vmovsd  %xmm1, (%r13)

        testq   %r15, %r15
        jz      .Lnextrow

        vbroadcastsd %xmm1, %ymm2
        leaq    8(%r13), %rax             /* dst = &A[i][k+1]     */
        movq    %r14, %r11                /* src = &A[k][k+1]     */
        movq    %r15, %rbp                /* remaining columns    */

        cmpq    $8, %rbp
        jl      .Lv4chk
.Lv8:
        vmovupd (%r11), %ymm3
        vmovupd 32(%r11), %ymm6
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm6, %ymm6
        vmovupd (%rax), %ymm4
        vmovupd 32(%rax), %ymm7
        vsubpd  %ymm3, %ymm4, %ymm4
        vsubpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm4, (%rax)
        vmovupd %ymm7, 32(%rax)
        addq    $64, %r11
        addq    $64, %rax
        subq    $8, %rbp
        cmpq    $8, %rbp
        jge     .Lv8
.Lv4chk:
        cmpq    $4, %rbp
        jl      .Ltail
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%rax), %ymm4
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %r11
        addq    $32, %rax
        subq    $4, %rbp
.Ltail:
        testq   %rbp, %rbp
        jz      .Lnextrow
.Ltailloop:
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%rax), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %r11
        addq    $8, %rax
        decq    %rbp
        jnz     .Ltailloop

.Lnextrow:
        addq    %r10, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .Lirowloop

.Lnextk:
        incq    %r8
        jmp     .Lkloop

/* ---------------------------------------------------------------- */
.Ldone:
        movq    %r9, %rax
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
