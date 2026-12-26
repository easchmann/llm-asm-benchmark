/* trmm: B = alpha * A^T * B
 *   A : m x m, row-major, unit lower triangular (diag implicit 1,
 *       only strictly lower part A[k*m+i], k>i, is read)
 *   B : m x n, row-major, overwritten
 *
 *   B_out[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k*m+i] * B[k][j] )
 *
 * Rows are processed with i ascending: row i only needs rows k>i, which
 * have not been modified yet, so the update can be done in place.
 *
 * SysV AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

    .text
    .globl  trmm
    .type   trmm,@function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha x4 (xmm15 low = alpha) */

    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = n*8  (B row stride in bytes) */
    movq    %rdi, %r13
    shlq    $3, %r13                /* r13 = m*8  (A row stride in bytes) */

    movq    %rcx, %r9               /* r9  = &B[i*n]            , i = 0 */
    movq    %rdx, %r10
    addq    %r13, %r10              /* r10 = &A[(i+1)*m + i]    , i = 0 */
    movq    %rcx, %r11
    addq    %r12, %r11              /* r11 = &B[(i+1)*n]        , i = 0 */
    movq    %rdi, %rbx
    decq    %rbx                    /* rbx = cnt = m-1-i        , i = 0 */
                                    /* rdi = number of rows remaining    */

/* ---------------------------------------------------------------- */
.Lrow_loop:
    movq    %r9,  %rax              /* rax = destination ptr &B[i*n+j] */
    movq    %r11, %rdx              /* rdx = &B[(i+1)*n + j]           */
    movq    %rsi, %rcx              /* rcx = remaining columns         */

/* ---- blocks of 16 doubles ---- */
.Lj16:
    cmpq    $16, %rcx
    jl      .Lj4
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmovupd 64(%rax), %ymm2
    vmovupd 96(%rax), %ymm3
    testq   %rbx, %rbx
    jz      .Lj16_scale
    movq    %r10, %r14              /* A walker */
    movq    %rdx, %r15              /* B walker */
    movq    %rbx, %r8               /* k count  */
.Lj16_k:
    vbroadcastsd (%r14), %ymm4
    vmulpd  (%r15), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r15), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%r15), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%r15), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %r13, %r14
    addq    %r12, %r15
    decq    %r8
    jnz     .Lj16_k
.Lj16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    $128, %rax
    addq    $128, %rdx
    subq    $16, %rcx
    jmp     .Lj16

/* ---- blocks of 4 doubles ---- */
.Lj4:
    cmpq    $4, %rcx
    jl      .Lj1
    vmovupd (%rax), %ymm0
    testq   %rbx, %rbx
    jz      .Lj4_scale
    movq    %r10, %r14
    movq    %rdx, %r15
    movq    %rbx, %r8
.Lj4_k:
    vbroadcastsd (%r14), %ymm4
    vmulpd  (%r15), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r13, %r14
    addq    %r12, %r15
    decq    %r8
    jnz     .Lj4_k
.Lj4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lj4

/* ---- scalar tail ---- */
.Lj1:
    testq   %rcx, %rcx
    jz      .Lrow_done
.Lj1_loop:
    vmovsd  (%rax), %xmm0
    testq   %rbx, %rbx
    jz      .Lj1_scale
    movq    %r10, %r14
    movq    %rdx, %r15
    movq    %rbx, %r8
.Lj1_k:
    vmovsd  (%r14), %xmm4
    vmulsd  (%r15), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r13, %r14
    addq    %r12, %r15
    decq    %r8
    jnz     .Lj1_k
.Lj1_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lj1_loop

.Lrow_done:
    addq    %r12, %r9               /* &B[i*n]       += n*8     */
    addq    %r12, %r11              /* &B[(i+1)*n]   += n*8     */
    addq    %r13, %r10              /* &A[(i+1)*m+i] += m*8 + 8 */
    addq    $8,   %r10
    decq    %rbx                    /* cnt-- */
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm,.-trmm
    .section .note.GNU-stack,"",@progbits
