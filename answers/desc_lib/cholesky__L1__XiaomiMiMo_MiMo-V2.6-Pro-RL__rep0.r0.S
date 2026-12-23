/*  cholesky(long n, double *A)

    In-place Cholesky factorisation of an n x n symmetric positive definite
    matrix stored row-major (element (i,j) == A[i*n+j]).

        for j = 0..n-1:
            d = A[j][j] - sum_{k<j} A[j][k]^2
            if !(d > 0)  return j+1
            A[j][j] = sqrt(d)
            for i = j+1..n-1:
                A[i][j] = (A[i][j] - sum_{k<j} A[i][k]*A[j][k]) / A[j][j]

    Returns 0 on success.  Actually only the strict lower triangle and the
    diagonal are read/written; entries (i,j) with j > i are never touched.

    Registers:
        r12 = n              r13 = A base        rbx = 8*n (row stride)
        r14 = j              r15 = &row j
        r10 = i              r11 = &row i        xmm4 = L[j][j]
*/

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* A */
        testq   %r12, %r12
        jle     .Lret0

        movq    %r12, %rbx
        shlq    $3, %rbx                /* rbx = 8n  (row stride in bytes) */
        xorq    %r14, %r14              /* r14 = j = 0 */
        movq    %r13, %r15              /* r15 = &A[j*n] */
        vpxor   %xmm0, %xmm0, %xmm0     /* 0.0 */

        .p2align 4
/* ===================== outer loop: column j ===================== */
.Louter:
        /* --- s = sum_{k<j} A[j][k]^2 --- */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 0 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* accumulator 1 */
        movq    %r15, %rax              /* walk over row j */
        movq    %r14, %rcx              /* remaining count = j */
        cmpq    $8, %rcx
        jb      .Lsq_one

        .p2align 4
.Lsq_two:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $64, %rax
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lsq_two

.Lsq_one:
        cmpq    $4, %rcx
        jb      .Lsq_horz
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32, %rax
        subq    $4, %rcx

.Lsq_horz:                              /* horizontal reduce of the ymm sums  */
        vaddpd  %ymm5, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* low lane = partial sum */

        cmpq    $2, %rcx                /* tail of 2 */
        jb      .Lsq_tail1
        vmovsd  (%rax), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vmovsd  8(%rax), %xmm3
        vmulsd  8(%rax), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $16, %rax
        subq    $2, %rcx
.Lsq_tail1:                             /* tail of 1 */
        testq   %rcx, %rcx
        jz      .Lsq_done
        vmovsd  (%rax), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
.Lsq_done:

        /* --- d = A[j][j] - s ;  need d > 0 --- */
        vmovsd  (%r15,%r14,8), %xmm3    /* A[j][j] */
        vsubsd  %xmm1, %xmm3, %xmm3     /* d */
        vucomisd %xmm0, %xmm3
        jbe     .Lfailed                /* d <= 0 or NaN -> !(d > 0) */

        vsqrtsd %xmm3, %xmm3, %xmm4     /* xmm4 = sqrt(d) = L[j][j] */
        vmovsd  %xmm4, (%r15,%r14,8)

        /* ---------------- rows i = j+1 .. n-1 ---------------- */
        movq    %r14, %r10
        incq    %r10                    /* i = j+1 */
        leaq    (%r15,%rbx), %r11       /* &A[i*n] */
        cmpq    %r12, %r10
        jge     .Lnext_col

        .p2align 4
.Lrow:
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    %r11, %rax              /* walk over row i */
        movq    %r15, %r8               /* walk over row j */
        movq    %r14, %rcx              /* count = j */
        cmpq    $8, %rcx
        jb      .Ldp_one

        .p2align 4
.Ldp_two:
        vmovupd (%rax), %ymm2
        vmovupd (%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%rax), %ymm2
        vmovupd 32(%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $64, %rax
        addq    $64, %r8
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Ldp_two

.Ldp_one:
        cmpq    $4, %rcx
        jb      .Ldp_horz
        vmovupd (%rax), %ymm2
        vmovupd (%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32, %rax
        addq    $32, %r8
        subq    $4, %rcx

.Ldp_horz:
        vaddpd  %ymm5, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        cmpq    $2, %rcx
        jb      .Ldp_tail1
        vmovsd  (%rax), %xmm2
        vmulsd  (%r8), %xmm2, %xmm2
        vmovsd  8(%rax), %xmm3
        vmulsd  8(%r8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $16, %rax
        addq    $16, %r8
        subq    $2, %rcx
.Ldp_tail1:
        testq   %rcx, %rcx
        jz      .Ldp_done
        vmovsd  (%rax), %xmm2
        vmulsd  (%r8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
.Ldp_done:
        vmovsd  (%r11,%r14,8), %xmm2    /* A[i][j] */
        vsubsd  %xmm1, %xmm2, %xmm2     /* A[i][j] - dot */
        vdivsd  %xmm4, %xmm2, %xmm2     /* / L[j][j] */
        vmovsd  %xmm2, (%r11,%r14,8)

        addq    %rbx, %r11              /* next row */
        incq    %r10
        cmpq    %r12, %r10
        jl      .Lrow

.Lnext_col:
        addq    %rbx, %r15              /* next row j in the row pointer */
        incq    %r14                    /* j++ */
        cmpq    %r12, %r14
        jl      .Louter

        xorl    %eax, %eax              /* success */
        jmp     .Lepilogue

.Lfailed:
        leaq    1(%r14), %rax           /* return j + 1 */
        jmp     .Lepilogue

.Lret0:
        xorl    %eax, %eax

.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
