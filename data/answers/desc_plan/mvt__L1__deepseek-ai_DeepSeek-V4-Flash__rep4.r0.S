/* mvt.s - implementation of matrix-vector multiply-transpose operation */
    .text
    .globl mvt

/* Function signature:
 * void mvt(long n, double *x1, double *x2, 
 *          const double *y_1, const double *y_2, const double *A)
 * 
 * System V calling convention:
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

mvt:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save n and A base pointer */
    movq    %rdi, %rbx          /* rbx = n */
    movq    %r9, %r14           /* r14 = A base pointer */
    
    /* Compute byte stride for rows: n * 8 */
    movq    %rbx, %r15
    shlq    $3, %r15            /* r15 = n * 8 (bytes per row) */

    /* ============ Phase 1: Row-wise (x1 update) ============ */
    
    /* Outer loop over rows i = 0 to n-1 */
    xorl    %r12d, %r12d        /* r12 = row index i */
.Lrow_outer:
    cmpq    %rbx, %r12
    jge     .Lcol_phase

    /* Initialize accumulator for this row */
    vxorpd  %ymm0, %ymm0, %ymm0  /* ymm0 = 0.0 */
    
    /* Compute base pointer for this row: A + i * n * 8 */
    movq    %r12, %rax
    imulq   %r15, %rax          /* rax = i * n * 8 */
    addq    %r14, %rax          /* rax = A + i*n*8 (row base) */
    movq    %rax, %r13          /* r13 = row base pointer */
    
    /* Inner loop over columns j, vectorized with AVX2 */
    xorl    %ecx, %ecx          /* j = 0 */
    movq    %rbx, %rdx          /* rdx = n (loop limit) */
    
    /* Check if n >= 8 for vectorized loop */
    cmpq    $8, %rbx
    jl      .Lrow_scalar_tail

    /* Vectorized loop: process 8 columns at a time */
    movq    %rbx, %rax
    shrq    $3, %rax            /* rax = n / 8 (number of vector iterations) */
    shlq    $3, %rax
    movq    %rax, %rdi          /* rdi = vector loop bound (n - n%8) */
    xorl    %ecx, %ecx          /* j = 0 */

.Lrow_vector_loop:
    cmpq    %rdi, %rcx
    jge     .Lrow_scalar_tail

    /* Load A[i*n + j .. j+7] */
    vmovupd (%r13,%rcx,8), %ymm1
    
    /* Load y_1[j .. j+7] */
    vmovupd (%rcx, %rcx, 0), %ymm2  /* placeholder - will fix
    movq    %rcx, %rax
    imulq   $8, %rax
    vmovupd (%r10,%rax), %ymm2  /* load y_1[j..j+7] */
    
    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $8, %rcx            /* j += 8 */
    jmp     .Lrow_vector_loop

.Lrow_scalar_tail:
    /* Handle remaining elements (0-7) */
    cmpq    %rbx, %rcx
    jge     .Lrow_reduce
    
.Lrow_scalar_loop:
    /* Load scalar A[i*n + j] */
    movq    %r13, %rax
    addq    %rcx, %rax
    imulq   $8, %rax
    movsd   (%r14,%rax), %xmm1  /* load A[i*n + j] */
    
    /* Load y_1[j] */
    movq    %rcx, %rax
    imulq   $8, %rax
    movsd   (%r10,%rax), %xmm2  /* load y_1[j] */
    
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lrow_scalar_loop

.Lrow_reduce:
    /* Horizontal reduction of ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1  /* extract high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0    /* add high+low */
    vhaddpd %xmm0, %xmm0, %xmm0    /* horizontal add */
    vmovsd  %xmm0, %xmm0, %xmm0    /* extract low 64 bits */
    
    /* Add to x1[i] */
    movq    %r12, %rax
    imulq   $8, %rax
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax)

    incq    %r12
    jmp     .Lrow_outer

    /* ============ Phase 2: Column-wise (x2 update) ============ */
.Lcol_phase:
    xorl    %r12d, %r12d        /* r12 = column index i */
    
.Lcol_outer:
    cmpq    %rbx, %r12
    jge     .Ldone

    /* Initialize accumulator for this column */
    vxorpd  %xmm0, %xmm0, %xmm0  /* xmm0 = 0.0 */
    
    /* Inner loop over rows j = 0 to n-1 (scalar) */
    xorl    %r13d, %r13d        /* r13 = row index j */
    
.Lcol_inner:
    cmpq    %rbx, %r13
    jge     .Lcol_finish
    
    /* Load A[j*n + i] = A_base + j*n*8 + i*8 */
    movq    %r13, %rax
    imulq   %r15, %rax          /* rax = j*n*8 */
    addq    %r12, %rax
    imulq   $8, %rax
    movsd   (%r14,%rax), %xmm1  /* load scalar A[j*n + i] */
    
    /* Load y_2[j] */
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   (%r8,%rax), %xmm2   /* load y_2[j] */
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r13
    jmp     .Lcol_inner

.Lcol_finish:
    /* Add to x2[i] */
    movq    %r12, %rax
    imulq   $8, %rax
    vaddsd  (%rdx,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax)

    incq    %r12
    jmp     .Lcol_outer

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
