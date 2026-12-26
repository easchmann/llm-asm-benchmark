/*
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Arguments (System V AMD64 ABI):
 *   RDI = nrows
 *   RSI = ncols
 *   RDX = rowptr
 *   RCX = col
 *   R8  = val
 *   R9  = x
 *   [RSP+8] = y (7th argument on stack)
 *
 * Computes: y[i] = sum(val[k] * x[col[k]]) for k in rowptr[i]..rowptr[i+1]-1
 */

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r12        /* nrows */
    movq    %rsi, %r13        /* ncols (unused) */
    movq    %rdx, %r14        /* rowptr */
    movq    %rcx, %r15        /* col */
    movq    %r8,  %rbx        /* val */
    movq    %r9,  %rbp        /* x */
    movq    56(%rsp), %rdi    /* y (7th arg at RSP+56 after 6 pushes: 6*8=48, retaddr=8, total=56) */

    /* Check if nrows == 0 (though spec says >= 1) */
    testq   %r12, %r12
    jle     .Ldone

    /* Zero YMM registers we'll use */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %ymm12, %ymm12, %ymm12
    vxorpd  %ymm13, %ymm13, %ymm13
    vxorpd  %ymm14, %ymm14, %ymm14
    vxorpd  %ymm15, %ymm15, %ymm15

    /* Main loop over rows */
    xorq    %rax, %rax        /* row index i = 0 */

.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Ldone

    /* Get row start and end indices */
    movq    (%r14,%rax,8), %r8        /* rowptr[i] */
    movq    8(%r14,%rax,8), %r9       /* rowptr[i+1] */
    subq    %r8, %r9                  /* nnz = rowptr[i+1] - rowptr[i] */
    je      .Lempty_row               /* Empty row */

    /* Initialize accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Check if we can vectorize (nnz >= 4) */
    cmpq    $4, %r9
    jl      .Lscalar_loop

    /* Vectorized loop - process 4 elements at a time */
    leaq    (%rbx,%r8,8), %rsi        /* val + rowptr[i] */
    leaq    (%r15,%r8,8), %rcx        /* col + rowptr[i] */
    movq    %r9, %r10
    shrq    $2, %r10                  /* r10 = nnz / 4 */
    testq   %r10, %r10
    je      .Lscalar_remainder

.Lvector_loop:
    /* Load 4 column indices */
    movq    (%rcx), %r8
    movq    8(%rcx), %r9
    movq    16(%rcx), %r10
    movq    24(%rcx), %r11

    /* Load 4 x values using scalar loads (indirect) */
    vmovsd  (%rbp,%r8,8), %xmm1
    vmovsd  (%rbp,%r9,8), %xmm2
    vmovsd  (%rbp,%r10,8), %xmm3
    vmovsd  (%rbp,%r11,8), %xmm4

    /* Combine into YMM register: [x0, x1, x2, x3] */
    vinsertf128 $0x1, %xmm2, %ymm1, %ymm1   /* ymm1 = [x0, x1] */
    vinsertf128 $0x1, %xmm4, %ymm3, %ymm3   /* ymm3 = [x2, x3] */
    vperm2f128  $0x20, %ymm3, %ymm1, %ymm1  /* ymm1 = [x0, x1, x2, x3] */

    /* Load 4 values */
    vmovupd (%rsi), %ymm2

    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Advance pointers */
    addq    $32, %rsi
    addq    $32, %rcx
    decq    %r10
    jne     .Lvector_loop

.Lscalar_remainder:
    /* Handle remaining 0-3 elements */
    andq    $3, %r9
    je      .Lhorizontal_sum

.Lscalar_loop:
    /* Scalar loop for small rows or remainder */
    movq    (%rcx), %r8
    vmovsd  (%rbp,%r8,8), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %r9
    jne     .Lscalar_loop

.Lhorizontal_sum:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $0x1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

    jmp     .Lnext_row

.Lempty_row:
    /* Empty row - store zero */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

.Lnext_row:
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
