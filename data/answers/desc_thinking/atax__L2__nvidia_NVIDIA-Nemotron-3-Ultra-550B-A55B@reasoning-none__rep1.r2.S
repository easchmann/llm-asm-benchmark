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
     * prologue
     * ----------------------------------------------------------*/
    pushq   %rbp
    movq    %rsp, %rbp

    /* arguments (System V AMD64) */
    /* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
    movq    %rdi, %r10          /* r10 = m */
    movq    %rsi, %r11          /* r11 = n */
    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = x */
    movq    %r8,  %r14          /* r14 = y */
    movq    %r9,  %r15          /* r15 = tmp */

    /* -----------------------------------------------------------
     * Phase 1 : tmp = A * x      (tmp length m)
     * ----------------------------------------------------------*/
    /* zero tmp[0..m-1] */
    testq   %r10, %r10
    jle     .Lphase2
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rdi
.Lzero_tmp:
    cmpq    $4, %r10
    jl      .Lzero_tmp_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %r10
    jmp     .Lzero_tmp
.Lzero_tmp_scalar:
    testq   %r10, %r10
    je      .Ltmp_zeroed
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %r10
    jmp     .Lzero_tmp_scalar
.Ltmp_zeroed:

    /* tmp[i] = sum_j A[i*n + j] * x[j] */
    movq    %r10, %rbp          /* save m in rbp */
    xorq    %rax, %rax          /* row index i = 0 */
.Lrow_loop:
    cmpq    %rbp, %rax
    jge     .Lphase2

    /* address of A[i*n] */
    imulq   %r11, %rax, %rdx    /* rdx = i * n */
    leaq    (%r12,%rdx,8), %rsi /* rsi = &A[i*n] */

    /* dot product of row i with x */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx              /* column index j = 0 */
.Ldot_loop:
    cmpq    %r11, %rcx
    jge     .Ldot_done
    /* process 4 doubles per iteration */
    leaq    4(%rcx), %rdx
    cmpq    %r11, %rdx
    jg      .Ldot_tail

    vmovupd (%rsi,%rcx,8), %ymm3
    vmovupd (%r13,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Ldot_loop

.Ldot_tail:
    /* handle remaining 1..3 elements */
    subq    %rcx, %r11
    movq    %r11, %rdx
    addq    %rcx, %r11            /* restore n */
.Ldot_scalar:
    testq   %rdx, %rdx
    je      .Ldot_done
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmovsd  (%r13,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rcx
    decq    %rdx
    jmp     .Ldot_scalar

.Ldot_done:
    /* horizontal add ymm1 -> xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rax,8)      /* tmp[i] = dot */

    incq    %rax
    jmp     .Lrow_loop

    /* -----------------------------------------------------------
     * Phase 2 : y = A^T * tmp     (y length n)
     * ----------------------------------------------------------*/
.Lphase2:
    /* zero y[0..n-1] */
    testq   %r11, %r11
    jle     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rdi
.Lzero_y:
    cmpq    $4, %r11
    jl      .Lzero_y_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %r11
    jmp     .Lzero_y
.Lzero_y_scalar:
    testq   %r11, %r11
    je      .Ly_zeroed
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %r11
    jmp     .Lzero_y_scalar
.Ly_zeroed:

    /* y[j] += sum_i A[i*n + j] * tmp[i] */
    movq    %r11, %rbp          /* save n in rbp */
    xorq    %rax, %rax          /* column index j = 0 */
.Lcol_loop:
    cmpq    %rbp, %rax
    jge     .Ldone

    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx              /* row index i = 0 */
.Lcol_dot_loop:
    cmpq    %r10, %rcx              /* r10 still holds m */
    jge     .Lcol_dot_done

    /* process 4 rows at a time */
    leaq    4(%rcx), %rdx
    cmpq    %r10, %rdx
    jg      .Lcol_dot_tail

    /* load 4 elements of column j from 4 consecutive rows */
    /* A[(i+0)*n + j], A[(i+1)*n + j], A[(i+2)*n + j], A[(i+3)*n + j] */
    /* addresses: r12 + (i*n + j)*8 */
    imulq   %r11, %rcx, %rsi        /* rsi = i * n */
    addq    %rax, %rsi              /* rsi = i*n + j */
    leaq    (%r12,%rsi,8), %rsi     /* rsi = &A[i*n+j] */

    /* Load 4 elements with scalar loads and pack into YMM */
    vmovsd  (%rsi), %xmm3
    leaq    (%r12,%r11,8), %rdi     /* rdi = n*8 (row stride in bytes) */
    vmovsd  (%rsi,%rdi,1), %xmm4
    vmovsd  (%rsi,%rdi,2), %xmm5
    vmovsd  (%rsi,%rdi,4), %xmm6

    vinsertf128 $1, %xmm4, %ymm3, %ymm3   /* ymm3 = [A0, A1] */
    vinsertf128 $1, %xmm6, %ymm5, %ymm5   /* ymm5 = [A2, A3] */
    vperm2f128  $0x20, %ymm5, %ymm3, %ymm3 /* ymm3 = [A0, A1, A2, A3] */

    /* load 4 tmp values */
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Lcol_dot_loop

.Lcol_dot_tail:
    subq    %rcx, %r10
    movq    %r10, %rdx
    addq    %rcx, %r10            /* restore m */
.Lcol_dot_scalar:
    testq   %rdx, %rdx
    je      .Lcol_dot_done
    imulq   %r11, %rcx, %rsi
    addq    %rax, %rsi
    vmovsd  (%r12,%rsi,8), %xmm3
    vmovsd  (%r15,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rcx
    decq    %rdx
    jmp     .Lcol_dot_scalar

.Lcol_dot_done:
    vmovsd  %xmm1, (%r14,%rax,8)      /* y[j] = dot */

    incq    %rax
    jmp     .Lcol_loop

.Ldone:
    vzeroupper
    leave
    ret

.size atax, .-atax
