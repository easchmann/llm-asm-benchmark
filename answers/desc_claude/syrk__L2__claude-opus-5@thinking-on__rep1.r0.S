/* syrk: C = alpha*A*A^T + beta*C  (lower triangle only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.
 * For j <= i:  C[i*n+j] = beta*C[i*n+j] + alpha * dot(A row i, A row j)
 */

    .text
    .globl  syrk
    .type   syrk, @function

/* horizontal sum of ymm \acc into low lane of xmm \acc, using \tmp */
.macro HSUM acc, tmp
    vextractf128 $1, \acc, \tmp
    vaddpd       \tmp, %xmm\()\acc\()_lo, \acc
.endm

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* keep alpha/beta out of the way */
    vmovapd %xmm0, %xmm15           /* alpha */
    vmovapd %xmm1, %xmm14           /* beta  */

    test    %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do */

    mov     %rsi, %rbp
    shl     $3, %rbp                /* rbp = m*8  (row stride of A, bytes) */
    mov     %rsi, %rax
    and     $-4, %rax               /* rax = m rounded down to multiple of 4 */

    xor     %r8, %r8                /* i = 0 */
    mov     %rdx, %r15              /* r15 = &C[i*n] */
    mov     %rcx, %r10              /* r10 = &A[i*m] */

/* ---------------------------------------------------------------- */
.Li_loop:
    xor     %r9, %r9                /* j = 0 */
    mov     %rcx, %r11              /* r11 = &A[j*m] */

/* ---- four columns j, j+1, j+2, j+3 at a time ---- */
.Lj4_loop:
    lea     3(%r9), %rdx
    cmp     %r8, %rdx
    jg      .Lj1_check              /* j+3 > i -> handle remainder singly */

    lea     (%r11,%rbp), %r12       /* row j+1 */
    lea     (%r12,%rbp), %r13       /* row j+2 */
    lea     (%r13,%rbp), %r14       /* row j+3 */

    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11

    xor     %rbx, %rbx              /* k = 0 */
    cmp     %rax, %rbx
    jge     .Lk4_done

.Lk4_loop:
    vmovupd (%r10,%rbx,8), %ymm0        /* a = A[i][k..k+3] */
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm8, %ymm8
    vmovupd (%r12,%rbx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm9, %ymm9
    vmovupd (%r13,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm10, %ymm10
    vmovupd (%r14,%rbx,8), %ymm12
    vmulpd  %ymm0, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    add     $4, %rbx
    cmp     %rax, %rbx
    jl      .Lk4_loop

.Lk4_done:
    /* horizontal reductions */
    vextractf128 $1, %ymm8, %xmm0
    vaddpd  %xmm0, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

    vextractf128 $1, %ymm9, %xmm0
    vaddpd  %xmm0, %xmm9, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm0
    vaddsd  %xmm0, %xmm9, %xmm9

    vextractf128 $1, %ymm10, %xmm0
    vaddpd  %xmm0, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10

    vextractf128 $1, %ymm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11

    /* scalar tail over k */
    cmp     %rsi, %rbx
    jge     .Lt4_done
.Lt4_loop:
    vmovsd  (%r10,%rbx,8), %xmm0
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    vmovsd  (%r12,%rbx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    vmovsd  (%r13,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm10, %xmm10
    vmovsd  (%r14,%rbx,8), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    add     $1, %rbx
    cmp     %rsi, %rbx
    jl      .Lt4_loop
.Lt4_done:

    /* C[i][j+t] = beta*C[i][j+t] + alpha*dot_t */
    vmulsd  %xmm15, %xmm8, %xmm8
    vmovsd  (%r15,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    vmovsd  %xmm8, (%r15,%r9,8)

    vmulsd  %xmm15, %xmm9, %xmm9
    vmovsd  8(%r15,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, 8(%r15,%r9,8)

    vmulsd  %xmm15, %xmm10, %xmm10
    vmovsd  16(%r15,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10
    vmovsd  %xmm10, 16(%r15,%r9,8)

    vmulsd  %xmm15, %xmm11, %xmm11
    vmovsd  24(%r15,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vmovsd  %xmm11, 24(%r15,%r9,8)

    add     $4, %r9
    lea     (%r14,%rbp), %r11       /* row j+4 */
    jmp     .Lj4_loop

/* ---- remaining single columns ---- */
.Lj1_check:
    cmp     %r8, %r9
    jg      .Lj_done

.Lj1_loop:
    vxorpd  %ymm8, %ymm8, %ymm8
    xor     %rbx, %rbx
    cmp     %rax, %rbx
    jge     .Lk1_done
.Lk1_loop:
    vmovupd (%r10,%rbx,8), %ymm0
    vmulpd  (%r11,%rbx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    add     $4, %rbx
    cmp     %rax, %rbx
    jl      .Lk1_loop
.Lk1_done:
    vextractf128 $1, %ymm8, %xmm0
    vaddpd  %xmm0, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

    cmp     %rsi, %rbx
    jge     .Lt1_done
.Lt1_loop:
    vmovsd  (%r10,%rbx,8), %xmm0
    vmulsd  (%r11,%rbx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    add     $1, %rbx
    cmp     %rsi, %rbx
    jl      .Lt1_loop
.Lt1_done:
    vmulsd  %xmm15, %xmm8, %xmm8
    vmovsd  (%r15,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    vmovsd  %xmm8, (%r15,%r9,8)

    add     %rbp, %r11              /* next row of A */
    add     $1, %r9
    cmp     %r8, %r9
    jle     .Lj1_loop

.Lj_done:
    add     %rbp, %r10              /* A row i += m*8 */
    lea     (%r15,%rdi,8), %r15     /* C row i += n*8 */
    add     $1, %r8
    cmp     %rdi, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
