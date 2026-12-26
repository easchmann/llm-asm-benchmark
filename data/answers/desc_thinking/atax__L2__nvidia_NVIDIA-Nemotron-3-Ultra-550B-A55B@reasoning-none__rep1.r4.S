.text
.global atax
.type   atax, @function

/*
 * void atax(long m, long n,
 *           const double *A,
 *           const double *x,
 *           double *y,
 *           double *tmp)
 *
 * y = A^T (A x)
 *   A  : m x n  (row major)
 *   x  : n
 *   y  : n   (output, initially undefined)
 *   tmp: m   (scratch for A*x)
 */
.align 16
atax:
    /* -----------------------------------------------------------
     * Prologue: save callee-saved registers per SysV ABI
     * rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
     * ----------------------------------------------------------*/
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %rdx, %r14          /* r14 = A */
    movq    %rcx, %r15          /* r15 = x */
    movq    %r8,  %rbp          /* rbp = y */
    movq    %r9,  %rbx          /* rbx = tmp */

    /* -----------------------------------------------------------
     * Phase 1 : tmp = A * x      (tmp length m)
     * ----------------------------------------------------------*/
    /* zero tmp[0..m-1] */
    testq   %r12, %r12
    jle     .Lphase2
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdi
.Lzero_tmp:
    cmpq    $4, %r12
    jl      .Lzero_tmp_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %r12
    jmp     .Lzero_tmp
.Lzero_tmp_scalar:
    testq   %r12, %r12
    je      .Ltmp_zeroed
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %r12
    jmp     .Lzero_tmp_scalar
.Ltmp_zeroed:

    /* tmp[i] = sum_j A[i*n + j] * x[j] */
    movq    %r12, %r10          /* r10 = m */
    xorq    %rax, %rax          /* row index i = 0 */
.Lrow_loop:
    cmpq    %r10, %rax
    jge     .Lphase2

    /* address of A[i*n] */
    imulq   %r13, %rax, %rdx    /* rdx = i * n */
    leaq    (%r14,%rdx,8), %rsi /* rsi = &A[i*n] */

    /* dot product of row i with x */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator */
    xorq    %rcx, %rcx              /* column index j = 0 */
.Ldot_loop:
    cmpq    %r13, %rcx
    jge     .Ldot_done
    /* process 4 doubles per iteration */
    leaq    4(%rcx), %rdx
    cmpq    %r13, %rdx
    jg      .Ldot_tail

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Ldot_loop

.Ldot_tail:
    /* handle remaining 1..3 elements */
    subq    %rcx, %r13
    movq    %r13, %rdx
    addq    %rcx, %r13            /* restore n */
.Ldot_scalar:
    testq   %rdx, %rdx
    je      .Ldot_done
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    decq    %rdx
    jmp     .Ldot_scalar

.Ldot_done:
    /* horizontal add ymm1 -> xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)      /* tmp[i] = dot */

    incq    %rax
    jmp     .Lrow_loop

    /* -----------------------------------------------------------
     * Phase 2 : y = A^T * tmp     (y length n)
     * ----------------------------------------------------------*/
.Lphase2:
    /* zero y[0..n-1] */
    testq   %r13, %r13
    jle     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbp, %rdi
.Lzero_y:
    cmpq    $4, %r13
    jl      .Lzero_y_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %r13
    jmp     .Lzero_y
.Lzero_y_scalar:
    testq   %r13, %r13
    je      .Ly_zeroed
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %r13
    jmp     .Lzero_y_scalar
.Ly_zeroed:

    /* y[j] += sum_i A[i*n + j] * tmp[i] */
    movq    %r13, %r10          /* r10 = n */
    xorq    %rax, %rax          /* column index j = 0 */
.Lcol_loop:
    cmpq    %r10, %rax
    jge     .Ldone

    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator */
    xorq    %rcx, %rcx              /* row index i = 0 */
.Lcol_dot_loop:
    cmpq    %r12, %rcx              /* r12 still holds m */
    jge     .Lcol_dot_done

    /* process 4 rows at a time */
    leaq    4(%rcx), %rdx
    cmpq    %r12, %rdx
    jg      .Lcol_dot_tail

    /* Load 4 elements of column j from 4 consecutive rows */
    /* A[i*n + j], A[(i+1)*n + j], A[(i+2)*n + j], A[(i+3)*n + j] */
    movq    %r13, %rsi            /* rsi = n */
    imulq   %rcx, %rsi            /* rsi = i * n */
    addq    %rax, %rsi            /* rsi = i*n + j */
    leaq    (%r14,%rsi,8), %rsi   /* rsi = &A[i*n + j] */
    leaq    (%r14,%r13,8), %rdi   /* rdi = row stride in bytes (n*8) */

    /* Scalar loads + pack into ymm3 = [A0,A1,A2,A3] */
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rsi,%rdi,1), %xmm4
    vmovsd  (%rsi,%rdi,2), %xmm5
    vmovsd  (%rsi,%rdi,4), %xmm6

    vinsertf128 $1, %xmm4, %ymm3, %ymm3   /* ymm3 = [A0, A1] */
    vinsertf128 $1, %xmm6, %ymm5, %ymm5   /* ymm5 = [A2, A3] */
    vperm2f128  $0x20, %ymm5, %ymm3, %ymm3 /* ymm3 = [A0, A1, A2, A3] */

    /* load 4 tmp values */
    vmovupd (%rbx,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Lcol_dot_loop

.Lcol_dot_tail:
    subq    %rcx, %r12
    movq    %r12, %rdx
    addq    %rcx, %r12            /* restore m */
.Lcol_dot_scalar:
    testq   %rdx, %rdx
    je      .Lcol_dot_done
    movq    %r13, %rsi
    imulq   %rcx, %rsi
    addq    %rax, %rsi
    vmovsd  (%r14,%rsi,8), %xmm3
    vmovsd  (%rbx,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rcx
    decq    %rdx
    jmp     .Lcol_dot_scalar

.Lcol_dot_done:
    /* horizontal add ymm1 -> scalar */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)      /* y[j] = dot */

    incq    %rax
    jmp     .Lcol_loop

.Ldone:
    vzeroupper
    /* -----------------------------------------------------------
     * Epilogue: restore callee-saved registers
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
