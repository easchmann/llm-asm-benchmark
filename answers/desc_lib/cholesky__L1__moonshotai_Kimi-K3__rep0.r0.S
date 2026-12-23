/* long cholesky(long n, double *A)
 *
 * In-place lower-triangular Cholesky factorization.
 *   %rdi = n, %rsi = A (row-major n x n doubles)
 * Returns 0 on success, j+1 if column j is not positive definite.
 *
 * Register usage:
 *   %r12 = n, %r13 = A, %rbx = j, %r14 = i
 *   %r15 = j & ~3 (AVX vector loop bound), %rcx = &A[j][0]
 *   %r9  = &A[i][0], %rdx = k, %rax = scratch
 *   %xmm7 = sqrt(d) = A[j][j] (divisor)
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
    movq    %rdi, %r12              /* n  */
    movq    %rsi, %r13              /* A  */
    xorl    %ebx, %ebx              /* j = 0 */

.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone                  /* j >= n: success */

    /* rcx = &A[j][0] = A + j*n */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rcx

    /* r15 = largest multiple of 4 <= j */
    movq    %rbx, %r15
    andq    $-4, %r15

    /* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */
    xorl    %edx, %edx              /* k = 0 */
.Lv1:
    cmpq    %r15, %rdx
    jge     .Lv1e
    vmovupd (%rcx,%rdx,8), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %rdx
    jmp     .Lv1
.Lv1e:
    /* horizontal sum of ymm1 -> xmm1 (scalar) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ls1:                               /* scalar tail */
    cmpq    %rbx, %rdx
    jge     .Ls1e
    vmovsd  (%rcx,%rdx,8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    incq    %rdx
    jmp     .Ls1
.Ls1e:
    vmovsd  (%rcx,%rbx,8), %xmm0    /* A[j][j] */
    vsubsd  %xmm1, %xmm0, %xmm0     /* d = A[j][j] - sum */

    /* if !(d > 0)  -> return j+1  (also catches NaN) */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jbe     .Lfail

    vsqrtsd %xmm0, %xmm0, %xmm7     /* xmm7 = sqrt(d) */
    vmovsd  %xmm7, (%rcx,%rbx,8)    /* A[j][j] = sqrt(d) */

    /* ---- for i = j+1 .. n-1 ---- */
    leaq    1(%rbx), %r14
.Liloop:
    cmpq    %r12, %r14
    jge     .Lidone

    /* r9 = &A[i][0] = A + i*n */
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9

    /* s = sum_{k<j} A[i][k] * A[j][k] */
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %edx, %edx
.Lv2:
    cmpq    %r15, %rdx
    jge     .Lv2e
    vmovupd (%r9,%rdx,8), %ymm0
    vmulpd  (%rcx,%rdx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %rdx
    jmp     .Lv2
.Lv2e:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ls2:                               /* scalar tail */
    cmpq    %rbx, %rdx
    jge     .Ls2e
    vmovsd  (%r9,%rdx,8), %xmm0
    vmulsd  (%rcx,%rdx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    incq    %rdx
    jmp     .Ls2
.Ls2e:
    /* A[i][j] = (A[i][j] - s) / A[j][j] */
    vmovsd  (%r9,%rbx,8), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rbx,8)

    incq    %r14
    jmp     .Liloop
.Lidone:
    incq    %rbx
    jmp     .Louter

.Lfail:
    leaq    1(%rbx), %rax           /* return j+1 */
    jmp     .Lret
.Ldone:
    xorl    %eax, %eax              /* return 0 */
.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
