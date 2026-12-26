/*
 * mvt(long n, double *x1, double *x2,
 *     const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64 args: %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1,
 *                      %r8 = y_2, %r9 = A
 *
 * Computed (exactly the order of the sequential C reference):
 *   for i: x1[i] += sum_j A[i*n + j] * y_1[j]     (row i, unit stride)
 *   for i: x2[i] += sum_j A[j*n + i] * y_2[j]     (column i, stride n)
 *
 * Implementation notes:
 *   - Phase 1 processes rows in interleaved groups of 4 (plus a scalar tail
 *     for n % 4 leftover rows).  Each row keeps one running accumulator and
 *     consumes j = 0..n-1 in ascending order with a rounded multiply and a
 *     rounded add, so results are bit-identical to the scalar C loops.
 *   - Phase 2 walks blocks of 16/8/4 columns (4/2/2 vector accumulators) and
 *     finishes leftover columns scalar.  For a fixed block, j runs
 *     0..n-1 in ascending order and every column lane accumulates
 *     A[j*n+i]*y_2[j] (rounded mul, then rounded add) in that same order;
 *     SIMD lanes only span the independent i dimension.  Hence also
 *     bit-identical to the sequential C loop.
 *   - Uses only AVX/AVX2 (no AVX-512, no FMA contraction, no calls).
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx
        shl     $3, %rbx                /* %rbx = 8*n = row stride; also length of y_* in bytes */

/* ================= phase 1: x1[i] += sum_j A[i*n+j]*y_1[j] ================ */
        mov     %r9, %r12               /* %r12 = &A[0] for current row group */
        xor     %r11, %r11              /* i = 0 */

        .p2align 4
.Lrow_group:
        mov     %rdi, %rax
        sub     %r11, %rax              /* rows remaining */
        cmp     $4, %rax
        jl      .Lrow_tail

        lea     (%r12,%rbx), %r13       /* row i+1 base */
        lea     (%r12,%rbx,2), %r14     /* row i+2 base */
        lea     (%r14,%rbx), %r15       /* row i+3 base */

        vmovsd  (%rsi), %xmm0           /* start accumulators from x1[i..i+3] */
        vmovsd  8(%rsi), %xmm1
        vmovsd  16(%rsi), %xmm2
        vmovsd  24(%rsi), %xmm3

        xor     %r10, %r10              /* j, in bytes */
        .p2align 4
.Lj4:
        vmovsd  (%rcx,%r10), %xmm4      /* y_1[j] */
        vmulsd  (%r12,%r10), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmulsd  (%r13,%r10), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vmulsd  (%r14,%r10), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  (%r15,%r10), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        add     $8, %r10
        cmp     %rbx, %r10
        jb      .Lj4

        vmovsd  %xmm0, (%rsi)
        vmovsd  %xmm1, 8(%rsi)
        vmovsd  %xmm2, 16(%rsi)
        vmovsd  %xmm3, 24(%rsi)

        add     $32, %rsi               /* &x1[i+4] */
        add     $4, %r11                /* i += 4 */
        lea     (%r12,%rbx,4), %r12     /* &A[(i+4)*n] */
        jmp     .Lrow_group

        .p2align 4
.Lrow_tail:                             /* 1..3 leftover rows, one at a time */
        cmp     %rdi, %r11
        jae     .Lmvt1_done
.Lsingle_row:
        vmovsd  (%rsi), %xmm0           /* x1[i] */
        xor     %r10, %r10
        .p2align 4
.Lj1:
        vmovsd  (%rcx,%r10), %xmm1      /* y_1[j] */
        vmulsd  (%r12,%r10), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %r10
        cmp     %rbx, %r10
        jb      .Lj1
        vmovsd  %xmm0, (%rsi)
        add     $8, %rsi
        add     %rbx, %r12
        add     $1, %r11
        cmp     %rdi, %r11
        jb      .Lsingle_row
.Lmvt1_done:

/* ================= phase 2: x2[i] += sum_j A[j*n+i]*y_2[j] ================ */
        mov     %rdx, %rsi              /* %rsi = &x2[i], walking */
        xor     %r10, %r10              /* column index i */

        .p2align 4
.Lcol16:                                /* blocks of 16 columns: 4 ymm accumulators */
        mov     %rdi, %rax
        sub     %r10, %rax              /* columns remaining */
        cmp     $16, %rax
        jl      .Lcol_tail

        vmovups (%rsi), %ymm0           /* x2[i..i+3] */
        vmovups 32(%rsi), %ymm1         /* x2[i+4..i+7] */
        vmovups 64(%rsi), %ymm2         /* x2[i+8..i+11] */
        vmovups 96(%rsi), %ymm3         /* x2[i+12..i+15] */
        lea     (%r9,%r10,8), %r14      /* %r14 = &A[0*n + i] */
        xor     %r11, %r11              /* j, in bytes */
        .p2align 4
.Lj16:
        vbroadcastsd    (%r8,%r11), %ymm4       /* y_2[j] in every lane */
        vmovups (%r14), %ymm5           /* A[j*n + i .. i+3] */
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovups 32(%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovups 64(%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovups 96(%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        add     $8, %r11
        add     %rbx, %r14              /* next row of A */
        cmp     %rbx, %r11
        jb      .Lj16

        vmovups %ymm0, (%rsi)
        vmovups %ymm1, 32(%rsi)
        vmovups %ymm2, 64(%rsi)
        vmovups %ymm3, 96(%rsi)
        add     $128, %rsi
        add     $16, %r10
        jmp     .Lcol16

        .p2align 4
.Lcol_tail:                             /* fewer than 16 columns left */
        mov     %rdi, %rax
        sub     %r10, %rax
        cmp     $8, %rax
        jl      .Ltail4
.Lblk8:                                 /* 8 columns: 2 ymm accumulators */
        vmovups (%rsi), %ymm0
        vmovups 32(%rsi), %ymm1
        lea     (%r9,%r10,8), %r14
        xor     %r11, %r11
        .p2align 4
.Lj8:
        vbroadcastsd    (%r8,%r11), %ymm4
        vmovups (%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovups 32(%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        add     $8, %r11
        add     %rbx, %r14
        cmp     %rbx, %r11
        jb      .Lj8
        vmovups %ymm0, (%rsi)
        vmovups %ymm1, 32(%rsi)
        add     $64, %rsi
        add     $8, %r10
        jmp     .Lcol_tail

        .p2align 4
.Ltail4:
        mov     %rdi, %rax
        sub     %r10, %rax
        cmp     $4, %rax
        jl      .Ltail_scalar
.Lblk4:                                 /* 4 columns: 2 xmm accumulators */
        vmovups (%rsi), %xmm0
        vmovups 16(%rsi), %xmm1
        lea     (%r9,%r10,8), %r14
        xor     %r11, %r11
        .p2align 4
.Lj4c:
        vmovddup (%r8,%r11), %xmm4      /* y_2[j] in both lanes */
        vmovups (%r14), %xmm5           /* A[j*n + i .. i+1] */
        vmulpd  %xmm5, %xmm4, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm0
        vmovups 16(%r14), %xmm5         /* A[j*n + i+2 .. i+3] */
        vmulpd  %xmm5, %xmm4, %xmm6
        vaddpd  %xmm6, %xmm1, %xmm1
        add     $8, %r11
        add     %rbx, %r14
        cmp     %rbx, %r11
        jb      .Lj4c
        vmovups %xmm0, (%rsi)
        vmovups %xmm1, 16(%rsi)
        add     $32, %rsi
        add     $4, %r10
        jmp     .Lcol_tail

.Ltail_scalar:                          /* 0..3 leftover columns */
        cmp     %rdi, %r10
        jae     .Ldone
.Lcol1:
        vmovsd  (%rsi), %xmm0           /* x2[i] */
        lea     (%r9,%r10,8), %r14      /* &A[0*n + i] */
        xor     %r11, %r11
        .p2align 4
.Lj1c:
        vmovsd  (%r8,%r11), %xmm1       /* y_2[j] */
        vmulsd  (%r14), %xmm1, %xmm2    /* A[j*n + i] * y_2[j] */
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %r11
        add     %rbx, %r14              /* &A[(j+1)*n + i] */
        cmp     %rbx, %r11
        jb      .Lj1c
        vmovsd  %xmm0, (%rsi)
        add     $8, %rsi
        add     $1, %r10
        jmp     .Ltail_scalar

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
