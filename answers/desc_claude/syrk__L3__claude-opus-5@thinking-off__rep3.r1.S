/* call-id: 034554 */
/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * for i in [0,n): for j in [0,i]:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * dot(A[i*m..], A[j*m..])
 */

    .text
    .globl  syrk
    .type   syrk, @function

/* Stack frame layout (relative to %rbp):
 *   -8(%rbp)  : saved %rbx
 *   -16(%rbp) : saved %r12
 *   -24(%rbp) : saved %r13
 *   -32(%rbp) : saved %r14
 *   -40(%rbp) : saved %r15
 *   -48 .. -112 : local spill area (allocated by sub $64)
 *
 * Spill slots must live BELOW -40(%rbp) so they do not clobber the
 * pushed callee-saved registers.
 */
#define S_N       -56(%rbp)     /* n            */
#define S_M       -64(%rbp)     /* m            */
#define S_ABASE   -72(%rbp)     /* A base ptr   */
#define S_JPAIRS  -80(%rbp)     /* ((i+1)&~1)   */
#define S_JCOUNT  -88(%rbp)     /* i+1          */

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* spill scalars */
    mov     %rdi, S_N
    mov     %rsi, S_M
    mov     %rcx, S_ABASE

    vbroadcastsd %xmm0, %ymm14          /* alpha */
    vbroadcastsd %xmm1, %ymm15          /* beta  */

    lea     0(,%rdi,8), %r12            /* r12 = n*8  C row stride */
    lea     0(,%rsi,8), %r13            /* r13 = m*8  A row stride */

    xor     %rbx, %rbx                  /* i = 0 */
    mov     %rdx, %r14                  /* r14 = &C[i*n] */
    mov     %rcx, %r15                  /* r15 = &A[i*m] */

/* ===================== loop over i ===================== */
.Li_loop:
    xor     %r11, %r11                  /* j = 0 */
    mov     S_ABASE, %r10               /* r10 = &A[j*m] (j=0) */

    lea     1(%rbx), %rax               /* i+1 */
    mov     %rax, S_JCOUNT
    and     $-2, %rax
    mov     %rax, S_JPAIRS

    test    %rax, %rax
    je      .Lj_tail_check

/* --------- two j's at a time --------- */
.Lj_pair_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    mov     %r15, %rdi                  /* pa = A + i*m     */
    mov     %r10, %rsi                  /* pb = A + j*m     */
    lea     (%r10,%r13), %rcx           /* pc = A + (j+1)*m */
    mov     S_M, %rdx                   /* krem = m         */

    cmp     $8, %rdx
    jl      .Lk4_chk_p

.Lk8_loop_p:
    vmovupd 0(%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd 0(%rsi), %ymm6
    vmovupd 32(%rsi), %ymm7
    vmovupd 0(%rcx), %ymm8
    vmovupd 32(%rcx), %ymm9

    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm5, %ymm9, %ymm9

    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm9, %ymm3, %ymm3

    add     $64, %rdi
    add     $64, %rsi
    add     $64, %rcx
    sub     $8, %rdx
    cmp     $8, %rdx
    jge     .Lk8_loop_p

.Lk4_chk_p:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    cmp     $4, %rdx
    jl      .Lk_horiz_p

    vmovupd 0(%rdi), %ymm4
    vmovupd 0(%rsi), %ymm6
    vmovupd 0(%rcx), %ymm8
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm1, %ymm1
    add     $32, %rdi
    add     $32, %rsi
    add     $32, %rcx
    sub     $4, %rdx

.Lk_horiz_p:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    test    %rdx, %rdx
    jle     .Lk_done_p

.Lk1_loop_p:
    vmovsd  0(%rdi), %xmm4
    vmovsd  0(%rsi), %xmm6
    vmovsd  0(%rcx), %xmm8
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm1, %xmm1
    add     $8, %rdi
    add     $8, %rsi
    add     $8, %rcx
    dec     %rdx
    jnz     .Lk1_loop_p

.Lk_done_p:
    vmovsd  0(%r14,%r11,8), %xmm6
    vmovsd  8(%r14,%r11,8), %xmm7
    vmulsd  %xmm15, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  %xmm6, 0(%r14,%r11,8)
    vmovsd  %xmm7, 8(%r14,%r11,8)

    add     $2, %r11
    lea     (%r10,%r13,2), %r10
    cmp     S_JPAIRS, %r11
    jl      .Lj_pair_loop

.Lj_tail_check:
    cmp     S_JCOUNT, %r11
    jge     .Lj_done

/* --------- single leftover j (the diagonal when i is even) --------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2

    mov     %r15, %rdi
    mov     %r10, %rsi
    mov     S_M, %rdx

    cmp     $8, %rdx
    jl      .Lk4_chk_s

.Lk8_loop_s:
    vmovupd 0(%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd 0(%rsi), %ymm6
    vmovupd 32(%rsi), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm2, %ymm2
    add     $64, %rdi
    add     $64, %rsi
    sub     $8, %rdx
    cmp     $8, %rdx
    jge     .Lk8_loop_s

.Lk4_chk_s:
    vaddpd  %ymm2, %ymm0, %ymm0

    cmp     $4, %rdx
    jl      .Lk_horiz_s

    vmovupd 0(%rdi), %ymm4
    vmovupd 0(%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx

.Lk_horiz_s:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    test    %rdx, %rdx
    jle     .Lk_done_s

.Lk1_loop_s:
    vmovsd  0(%rdi), %xmm4
    vmovsd  0(%rsi), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jnz     .Lk1_loop_s

.Lk_done_s:
    vmovsd  0(%r14,%r11,8), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, 0(%r14,%r11,8)

.Lj_done:
    inc     %rbx
    add     %r12, %r14
    add     %r13, %r15
    cmp     S_N, %rbx
    jl      .Li_loop

.Ldone:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
