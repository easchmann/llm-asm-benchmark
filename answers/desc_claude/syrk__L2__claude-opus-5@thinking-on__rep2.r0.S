/* syrk: C = alpha*A*A^T + beta*C, lower triangle only
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.
 * For i = 0..n-1, j = 0..i:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
 *
 * SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text

/* horizontal sum of a ymm accumulator into the low double of \xm
 *   \ym : ymm name of accumulator
 *   \xm : corresponding xmm name
 *   \xt : scratch xmm
 */
    .macro  HSUM ym, xm, xt
    vextractf128 $1, \ym, \xt
    vaddpd  \xt, \xm, \xm
    vunpckhpd \xm, \xm, \xt
    vaddsd  \xt, \xm, \xm
    .endm

    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    test    %rdi, %rdi
    jle     .Lret
    test    %rsi, %rsi
    jle     .Lret

    vmovapd %xmm0, %xmm14           /* alpha (scalar) */
    vmovapd %xmm1, %xmm15           /* beta  (scalar) */

    mov     %rsi, %r9
    shl     $3, %r9                 /* r9 = m*8  : A row stride in bytes */
    mov     %r9, (%rsp)             /* [rsp+0]  = m*8                    */
    mov     %r9, %rax
    and     $-32, %rax               /* (m & ~3)*8 : bytes done by 4-wide */
    mov     %rax, 8(%rsp)           /* [rsp+8]  = mv                     */
    mov     %r9, %rax
    shl     $2, %rax
    mov     %rax, 16(%rsp)          /* [rsp+16] = 4*m*8                  */

    mov     %rdi, %r10
    shl     $3, %r10                /* r10 = n*8 : C row stride in bytes */

    xor     %r11, %r11              /* i = 0        */
    mov     %rcx, %r12              /* Ai = A       */
    mov     %rdx, %r13              /* Ci = C       */

/* ---------------- loop over i ---------------- */
.Li:
    xor     %rbx, %rbx              /* j = 0        */
    mov     %rcx, %rbp              /* Aj = A       */
    lea     1(%r11), %r14           /* limit = i+1  */

/* ------- 4 columns of C at a time ------- */
.Lj4chk:
    lea     4(%rbx), %rax
    cmp     %r14, %rax
    ja      .Lj1chk

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    lea     (%rbp,%r9), %rsi        /* Aj+1 */
    lea     (%rsi,%r9), %r8         /* Aj+2 */
    lea     (%r8,%r9), %rax         /* Aj+3 */

    xor     %r15, %r15              /* k byte offset */
    cmpq    $0, 8(%rsp)
    je      .Lj4red

.Lk4:
    vmovupd (%r12,%r15), %ymm4
    vmulpd  (%rbp,%r15), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%rsi,%r15), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  (%r8,%r15), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rax,%r15), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r15
    cmp     8(%rsp), %r15
    jb      .Lk4

.Lj4red:
    HSUM    %ymm0, %xmm0, %xmm8
    HSUM    %ymm1, %xmm1, %xmm8
    HSUM    %ymm2, %xmm2, %xmm8
    HSUM    %ymm3, %xmm3, %xmm8

    /* scalar tail over k */
    cmp     (%rsp), %r15
    jae     .Lj4store
.Lk4r:
    vmovsd  (%r12,%r15), %xmm4
    vmulsd  (%rbp,%r15), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  (%rsi,%r15), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmulsd  (%r8,%r15), %xmm4, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rax,%r15), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    add     $8, %r15
    cmp     (%rsp), %r15
    jb      .Lk4r

.Lj4store:
    lea     (%r13,%rbx,8), %rax     /* &C[i*n+j] */

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  8(%rax), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rax)

    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  16(%rax), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rax)

    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  24(%rax), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%rax)

    add     16(%rsp), %rbp          /* Aj += 4*m*8 */
    add     $4, %rbx
    jmp     .Lj4chk

/* ------- leftover columns, one at a time ------- */
.Lj1chk:
    cmp     %r14, %rbx
    jae     .Ljdone
.Lj1:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r15, %r15
    cmpq    $0, 8(%rsp)
    je      .Lj1red
.Lk1:
    vmovupd (%r12,%r15), %ymm4
    vmulpd  (%rbp,%r15), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $32, %r15
    cmp     8(%rsp), %r15
    jb      .Lk1
.Lj1red:
    HSUM    %ymm0, %xmm0, %xmm8

    cmp     (%rsp), %r15
    jae     .Lj1store
.Lk1r:
    vmovsd  (%r12,%r15), %xmm4
    vmulsd  (%rbp,%r15), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     $8, %r15
    cmp     (%rsp), %r15
    jb      .Lk1r

.Lj1store:
    lea     (%r13,%rbx,8), %rax
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    add     %r9, %rbp               /* Aj += m*8 */
    inc     %rbx
    cmp     %r14, %rbx
    jb      .Lj1

.Ljdone:
    add     %r9, %r12               /* Ai += m*8 */
    add     %r10, %r13              /* Ci += n*8 */
    inc     %r11
    cmp     %rdi, %r11
    jb      .Li

.Lret:
    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
