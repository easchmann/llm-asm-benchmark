/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR sparse matrix - vector product  (System V AMD64 ABI, GNU assembler).
 *
 *   y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Inner loop: 4-wide AVX accumulation with a manual gather of the x
 * elements (scalar loads + shuffles), unrolled 2x, followed by a
 * 4-wide flush and a scalar tail kept in two scalar accumulators.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbp                    # frame pointer -> 7th argument
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    16(%rbp), %r10          # r10 = y          (cursor)
        movq    %rcx, %r11              # r11 = col        (cursor)
        movq    %r8,  %rbx              # rbx = val        (cursor)
        # rdi = rows left, rdx = rowptr (cursor), r9 = x (base)
        # %rsi (%rcx) no longer needed

        .p2align 4
.Lrow:
        movq    8(%rdx), %rsi           # nnz = rowptr[i+1] - rowptr[i]
        subq    (%rdx), %rsi
        addq    $8, %rdx

        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %xmm7, %xmm7, %xmm7     # scalar tail accumulators
        vxorpd  %xmm8, %xmm8, %xmm8

        cmpq    $8, %rsi
        jb      .Llt8

        .p2align 4
.Lloop8:
        /* ---- elements k+0 .. k+3 ---- */
        movq    (%r11), %rax
        movq    8(%r11), %r12
        movq    16(%r11), %r13
        movq    24(%r11), %r14
        vmovsd  (%r9,%rax,8), %xmm5
        vmovsd  (%r9,%r12,8), %xmm6
        vmovsd  (%r9,%r13,8), %xmm10
        vmovsd  (%r9,%r14,8), %xmm11
        vunpcklpd %xmm6, %xmm5, %xmm5           # [x0 x1]
        vunpcklpd %xmm11, %xmm10, %xmm10        # [x2 x3]
        vinsertf128 $1, %xmm10, %ymm5, %ymm5    # [x0 x1 x2 x3]
        vmovupd (%rbx), %ymm9
        vmulpd  %ymm9, %ymm5, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0

        /* ---- elements k+4 .. k+7 ---- */
        movq    32(%r11), %rax
        movq    40(%r11), %r12
        movq    48(%r11), %r13
        movq    56(%r11), %r14
        vmovsd  (%r9,%rax,8), %xmm5
        vmovsd  (%r9,%r12,8), %xmm6
        vmovsd  (%r9,%r13,8), %xmm10
        vmovsd  (%r9,%r14,8), %xmm11
        vunpcklpd %xmm6, %xmm5, %xmm5
        vunpcklpd %xmm11, %xmm10, %xmm10
        vinsertf128 $1, %xmm10, %ymm5, %ymm5
        vmovupd 32(%rbx), %ymm9
        vmulpd  %ymm9, %ymm5, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1

        addq    $64, %rbx
        addq    $64, %r11
        subq    $8, %rsi
        cmpq    $8, %rsi
        jae     .Lloop8

.Llt8:
        cmpq    $4, %rsi
        jb      .Ltail

        /* ---- one group of four ---- */
        movq    (%r11), %rax
        movq    8(%r11), %r12
        movq    16(%r11), %r13
        movq    24(%r11), %r14
        vmovsd  (%r9,%rax,8), %xmm5
        vmovsd  (%r9,%r12,8), %xmm6
        vmovsd  (%r9,%r13,8), %xmm10
        vmovsd  (%r9,%r14,8), %xmm11
        vunpcklpd %xmm6, %xmm5, %xmm5
        vunpcklpd %xmm11, %xmm10, %xmm10
        vinsertf128 $1, %xmm10, %ymm5, %ymm5
        vmovupd (%rbx), %ymm9
        vmulpd  %ymm9, %ymm5, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2

        addq    $32, %rbx
        addq    $32, %r11
        subq    $4, %rsi

        /* ---- scalar tail (0 .. 3 elements) ---- */
.Ltail:
        testq   %rsi, %rsi
        jz      .Lreduce
.Ltail2:
        cmpq    $2, %rsi
        jb      .Ltail1
        movq    (%r11), %rax
        movq    8(%r11), %r12
        vmovsd  (%rbx), %xmm5
        vmovsd  8(%rbx), %xmm6
        vmulsd  (%r9,%rax,8), %xmm5, %xmm5
        vmulsd  (%r9,%r12,8), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm8, %xmm8
        addq    $16, %rbx
        addq    $16, %r11
        subq    $2, %rsi
        jmp     .Ltail2
.Ltail1:
        testq   %rsi, %rsi
        jz      .Lreduce
        movq    (%r11), %rax
        vmovsd  (%rbx), %xmm5
        vmulsd  (%r9,%rax,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7

        /* ---- horizontal reduction and store ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0             # [a0+a2, a1+a3]
        vunpckhpd %xmm0, %xmm0, %xmm5           # [a1+a3, a1+a3]
        vaddsd  %xmm5, %xmm0, %xmm0             # full vector sum
        vaddsd  %xmm7, %xmm0, %xmm0             # + tail
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10

        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv
