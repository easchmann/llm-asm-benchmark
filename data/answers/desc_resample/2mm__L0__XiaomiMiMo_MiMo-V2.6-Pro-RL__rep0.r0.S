/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp,
 *          const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
 *   D  [i*nl+j] = beta  * D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
 *
 *   All matrices are row-major.
 *
 *   Register map inside the routine
 *     r12 = ni
 *     r13 = 8*nj   (row stride of B and tmp)
 *     r14 = 8*nk   (row stride of A)
 *     r15 = 8*nl   (row stride of C and D)
 *     rbx = B, rbp = C, r8 = tmp, r9 = A
 *     0(%rsp)  D
 *     8(%rsp)  nk
 *     16(%rsp) nj
 *     24(%rsp) base pointer of the current column block
 *     ymm14 = alpha broadcast, ymm15 = beta broadcast
 *     ymm0..3, ymm8..11 = accumulators of the 32 column kernel
 *     ymm12 = scalar value broadcast for the k loop
 *
 *   Both loops walk the j dimension in blocks of 32 columns (8 ymm
 *   accumulators, one per 4 columns).  Remaining 8..31 columns are done by
 *   an 8 column kernel and whatever is left (1..7 columns) by a scalar
 *   kernel.  The k dimension is the innermost dimension of the vector code,
 *   so B/C are read with a contiguous 256 bit load per step and the per
 *   column sums are accumulated in the original k order.
 */

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    /* pull the three stack arguments before pushing anything */
    movq    8(%rsp), %rax               /* B  (9th argument) */
    movq    16(%rsp), %r10              /* C  (10th argument) */
    movq    24(%rsp), %r11              /* D  (11th argument) */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11                        /* D */
    pushq   %r10                        /* C */
    pushq   %rax                        /* B */
    subq    $64, %rsp

    movq    64(%rsp), %rbx              /* rbx = B */
    movq    72(%rsp), %rbp              /* rbp = C */
    movq    80(%rsp), %r11
    movq    %r11, 0(%rsp)               /* D */

    movq    %rdi, %r12                  /* r12 = ni            */
    movq    %rdx, 8(%rsp)               /* nk (k count, loop 1) */
    movq    %rsi, 16(%rsp)              /* nj (col count / k count loop 2) */

    movq    %rdx, %r14
    shlq    $3, %r14                    /* r14 = 8*nk  (A row stride)   */
    movq    %rsi, %r13
    shlq    $3, %r13                    /* r13 = 8*nj  (B/tmp row stride) */
    movq    %rcx, %r15
    shlq    $3, %r15                    /* r15 = 8*nl  (C/D row stride)   */

    vbroadcastsd %xmm0, %ymm14          /* alpha */
    vbroadcastsd %xmm1, %ymm15          /* beta  */

    /* ===================================================================
     * Phase 1:  tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j]
     * =================================================================== */
    xorq    %r10, %r10                  /* byte offset of the column block */
    movq    16(%rsp), %rdi              /* remaining columns */

.Lp1_cols32:
    cmpq    $32, %rdi
    jb      .Lp1_cols8

    leaq    (%rbx,%r10), %rsi
    movq    %rsi, 24(%rsp)              /* B block base (k = 0) */
    leaq    (%r8,%r10), %r11            /* tmp block base       */
    movq    %r9, %rax                   /* aptr = A             */
    movq    %r12, %rdx                  /* i counter = ni       */

.Lp1_i32:
    vxorpd  %ymm0,  %ymm0,  %ymm0
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    movq    24(%rsp), %rsi              /* restart the B block  */
    movq    8(%rsp), %rcx               /* k counter = nk       */

.Lp1_k32:
    vbroadcastsd  (%rax), %ymm12        /* A[i*nk+k]            */
    addq    $8, %rax
    vmulpd  %ymm14, %ymm12, %ymm12      /* alpha * A[i*nk+k]    */
    vfmadd231pd 0(%rsi),   %ymm12, %ymm0
    vfmadd231pd 32(%rsi),  %ymm12, %ymm1
    vfmadd231pd 64(%rsi),  %ymm12, %ymm2
    vfmadd231pd 96(%rsi),  %ymm12, %ymm3
    vfmadd231pd 128(%rsi), %ymm12, %ymm8
    vfmadd231pd 160(%rsi), %ymm12, %ymm9
    vfmadd231pd 192(%rsi), %ymm12, %ymm10
    vfmadd231pd 224(%rsi), %ymm12, %ymm11
    addq    %r13, %rsi                  /* next row of B        */
    decq    %rcx
    jnz     .Lp1_k32

    vmovupd %ymm0,  0(%r11)
    vmovupd %ymm1,  32(%r11)
    vmovupd %ymm2,  64(%r11)
    vmovupd %ymm3,  96(%r11)
    vmovupd %ymm8,  128(%r11)
    vmovupd %ymm9,  160(%r11)
    vmovupd %ymm10, 192(%r11)
    vmovupd %ymm11, 224(%r11)
    addq    %r13, %r11                  /* next row of tmp      */
    decq    %rdx
    jnz     .Lp1_i32

    addq    $256, %r10
    subq    $32, %rdi
    jmp     .Lp1_cols32

    /* 8 column kernel */
.Lp1_cols8:
    cmpq    $8, %rdi
    jb      .Lp1_tail

    leaq    (%rbx,%r10), %rsi
    movq    %rsi, 24(%rsp)
    leaq    (%r8,%r10), %r11
    movq    %r9, %rax
    movq    %r12, %rdx

.Lp1_i8:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rcx

.Lp1_k8:
    vbroadcastsd  (%rax), %ymm12
    addq    $8, %rax
    vmulpd  %ymm14, %ymm12, %ymm12
    vfmadd231pd 0(%rsi),  %ymm12, %ymm0
    vfmadd231pd 32(%rsi), %ymm12, %ymm1
    addq    %r13, %rsi
    decq    %rcx
    jnz     .Lp1_k8

    vmovupd %ymm0, 0(%r11)
    vmovupd %ymm1, 32(%r11)
    addq    %r13, %r11
    decq    %rdx
    jnz     .Lp1_i8

    addq    $64, %r10
    subq    $8, %rdi
    jmp     .Lp1_cols8

    /* scalar column(s) : 1..7 left */
.Lp1_tail:
    testq   %rdi, %rdi
    jz      .Lp2_start

.Lp1_col:
    leaq    (%rbx,%r10), %rsi
    movq    %rsi, 24(%rsp)
    leaq    (%r8,%r10), %r11
    movq    %r9, %rax
    movq    %r12, %rdx

.Lp1_ti:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rcx

.Lp1_tk:
    vmovsd  (%rax), %xmm12
    addq    $8, %rax
    vmulsd  %xmm14, %xmm12, %xmm12
    vfmadd231sd (%rsi), %xmm12, %xmm0
    addq    %r13, %rsi
    decq    %rcx
    jnz     .Lp1_tk

    vmovsd  %xmm0, (%r11)
    addq    %r13, %r11
    decq    %rdx
    jnz     .Lp1_ti

    addq    $8, %r10
    decq    %rdi
    jnz     .Lp1_col

    /* ===================================================================
     * Phase 2:  D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j]
     * =================================================================== */
.Lp2_start:
    xorq    %r10, %r10
    movq    16(%rsp), %rdi

.Lp2_cols32:
    cmpq    $32, %rdi
    jb      .Lp2_cols8

    leaq    (%rbp,%r10), %rsi
    movq    %rsi, 24(%rsp)              /* C block base (k = 0) */
    movq    %r8, %rax                   /* tptr = tmp           */
    movq    0(%rsp), %r11
    addq    %r10, %r11                  /* dptr = D + joffset   */
    movq    %r12, %rdx                  /* i counter = ni       */

.Lp2_i32:
    vxorpd  %ymm0,  %ymm0,  %ymm0
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    movq    24(%rsp), %rsi
    movq    16(%rsp), %rcx              /* k counter = nj       */

.Lp2_k32:
    vbroadcastsd  (%rax), %ymm12        /* tmp[i*nj+k]          */
    addq    $8, %rax
    vfmadd231pd 0(%rsi),   %ymm12, %ymm0
    vfmadd231pd 32(%rsi),  %ymm12, %ymm1
    vfmadd231pd 64(%rsi),  %ymm12, %ymm2
    vfmadd231pd 96(%rsi),  %ymm12, %ymm3
    vfmadd231pd 128(%rsi), %ymm12, %ymm8
    vfmadd231pd 160(%rsi), %ymm12, %ymm9
    vfmadd231pd 192(%rsi), %ymm12, %ymm10
    vfmadd231pd 224(%rsi), %ymm12, %ymm11
    addq    %r15, %rsi                  /* next row of C        */
    decq    %rcx
    jnz     .Lp2_k32

    /* acc += beta * D */
    vfmadd231pd 0(%r11),   %ymm15, %ymm0
    vfmadd231pd 32(%r11),  %ymm15, %ymm1
    vfmadd231pd 64(%r11),  %ymm15, %ymm2
    vfmadd231pd 96(%r11),  %ymm15, %ymm3
    vfmadd231pd 128(%r11), %ymm15, %ymm8
    vfmadd231pd 160(%r11), %ymm15, %ymm9
    vfmadd231pd 192(%r11), %ymm15, %ymm10
    vfmadd231pd 224(%r11), %ymm15, %ymm11

    vmovupd %ymm0,  0(%r11)
    vmovupd %ymm1,  32(%r11)
    vmovupd %ymm2,  64(%r11)
    vmovupd %ymm3,  96(%r11)
    vmovupd %ymm8,  128(%r11)
    vmovupd %ymm9,  160(%r11)
    vmovupd %ymm10, 192(%r11)
    vmovupd %ymm11, 224(%r11)
    addq    %r15, %r11                  /* next row of D        */
    decq    %rdx
    jnz     .Lp2_i32

    addq    $256, %r10
    subq    $32, %rdi
    jmp     .Lp2_cols32

    /* 8 column kernel */
.Lp2_cols8:
    cmpq    $8, %rdi
    jb      .Lp2_tail

    leaq    (%rbp,%r10), %rsi
    movq    %rsi, 24(%rsp)
    movq    %r8, %rax
    movq    0(%rsp), %r11
    addq    %r10, %r11
    movq    %r12, %rdx

.Lp2_i8:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    24(%rsp), %rsi
    movq    16(%rsp), %rcx

.Lp2_k8:
    vbroadcastsd  (%rax), %ymm12
    addq    $8, %rax
    vfmadd231pd 0(%rsi),  %ymm12, %ymm0
    vfmadd231pd 32(%rsi), %ymm12, %ymm1
    addq    %r15, %rsi
    decq    %rcx
    jnz     .Lp2_k8

    vfmadd231pd 0(%r11),  %ymm15, %ymm0
    vfmadd231pd 32(%r11), %ymm15, %ymm1
    vmovupd %ymm0, 0(%r11)
    vmovupd %ymm1, 32(%r11)
    addq    %r15, %r11
    decq    %rdx
    jnz     .Lp2_i8

    addq    $64, %r10
    subq    $8, %rdi
    jmp     .Lp2_cols8

    /* scalar column(s) : 1..7 left */
.Lp2_tail:
    testq   %rdi, %rdi
    jz      .Ldone

.Lp2_col:
    leaq    (%rbp,%r10), %rsi
    movq    %rsi, 24(%rsp)              /* C column base (k = 0) */
    movq    %r8, %rax                   /* tptr = tmp            */
    movq    0(%rsp), %r11
    addq    %r10, %r11                  /* dptr                  */
    movq    %r12, %rdx

.Lp2_ti:
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0        /* beta * D[i*nl+j]      */
    movq    24(%rsp), %rsi
    movq    16(%rsp), %rcx

.Lp2_tk:
    vmovsd  (%rax), %xmm12
    addq    $8, %rax
    vfmadd231sd (%rsi), %xmm12, %xmm0
    addq    %r15, %rsi
    decq    %rcx
    jnz     .Lp2_tk

    vmovsd  %xmm0, (%r11)
    addq    %r15, %r11
    decq    %rdx
    jnz     .Lp2_ti

    addq    $8, %r10
    decq    %rdi
    jnz     .Lp2_col

.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %rax                        /* discard stored B */
    popq    %r10                        /* discard stored C */
    popq    %r11                        /* discard stored D */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
