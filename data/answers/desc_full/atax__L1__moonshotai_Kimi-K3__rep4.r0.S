/* atax: y = A^T (A x)
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 * A is row-major m x n: A[i*n + j].
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx

    /* rbx = n rounded down to a multiple of 4 (vector trip count) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* ---- y[0..n) = 0 ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11              /* j = 0 */
.Lzy_vec:
    cmpq    %rbx, %r11
    jae     .Lzy_tail
    vmovupd %ymm0, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Lzy_vec
.Lzy_tail:
    cmpq    %rsi, %r11
    jae     .Lzy_done
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .Lzy_tail
.Lzy_done:

    xorq    %r10, %r10              /* i = 0 */
.Louter:
    cmpq    %rdi, %r10
    jae     .Ldone

    /* rax = &A[i*n] (row pointer) */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %rax

    /* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
    xorq    %r11, %r11              /* j = 0 */
.Ldot_vec:
    cmpq    %rbx, %r11
    jae     .Ldot_reduce
    vmovupd (%rax,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of ymm0 into xmm0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_tail:
    cmpq    %rsi, %r11
    jae     .Ldot_done
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9,%r10,8)     /* store tmp[i] */
    vbroadcastsd %xmm0, %ymm3       /* ymm3 = tmp[i] splat */

    /* ---- y[j] += A[i][j] * tmp[i] ---- */
    xorq    %r11, %r11              /* j = 0 */
.Ly_vec:
    cmpq    %rbx, %r11
    jae     .Ly_tail
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Ly_vec
.Ly_tail:
    cmpq    %rsi, %r11
    jae     .Ly_done
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     /* xmm0 low still holds tmp[i] */
    vaddsd  (%r8,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    incq    %r11
    jmp     .Ly_tail
.Ly_done:

    incq    %r10
    jmp     .Louter

.Ldone:
    popq    %rbx
    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
