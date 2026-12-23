    .text
    .globl syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]   for j <= i
 */
syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm14        /* alpha */
    vbroadcastsd %xmm1, %ymm15        /* beta  */

    /* r8 = m*8 (row stride of A in bytes) */
    mov     %rsi, %r8
    shl     $3, %r8

    xor     %r9, %r9                  /* i = 0 */
    mov     %rcx, %r10                /* Ai = A + i*m*8 */
    mov     %rdx, %r11                /* Ci = C + i*n*8 */

.Li_loop:
    /* ---- inner loop over j = 0 .. i ---- */
    mov     %rcx, %r12                /* Aj = A (j = 0) */
    xor     %r13, %r13                /* j = 0 */
    mov     %r9, %r14                 /* r14 = i */

.Lj_pair_check:
    /* do a pair if j+1 <= i  */
    lea     1(%r13), %rax
    cmp     %r14, %rax
    jg      .Lj_single_check          /* j+1 > i -> no full pair left */

    /* ===== two j at once: j and j+1 ===== */
    lea     (%r12,%r8), %r15          /* Aj1 = Aj + m*8 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1       /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2       /* acc0b */
    vxorpd  %ymm3, %ymm3, %ymm3       /* acc1b */

    xor     %rbx, %rbx                /* k = 0 */
    mov     %rsi, %rax
    and     $-8, %rax                 /* m8 = m & ~7 */
    je      .Lp_k4

.Lp_k8:
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd 32(%r10,%rbx,8), %ymm5
    vmovupd (%r12,%rbx,8), %ymm6
    vmovupd 32(%r12,%rbx,8), %ymm7
    vmovupd (%r15,%rbx,8), %ymm8
    vmovupd 32(%r15,%rbx,8), %ymm9
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm9, %ymm3, %ymm3
    add     $8, %rbx
    cmp     %rax, %rbx
    jb      .Lp_k8

.Lp_k4:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    mov     %rsi, %rax
    and     $-4, %rax                 /* m4 = m & ~3 */
    cmp     %rax, %rbx
    jae     .Lp_k1

.Lp_k4_loop:
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd (%r12,%rbx,8), %ymm6
    vmovupd (%r15,%rbx,8), %ymm8
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm1, %ymm1
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      .Lp_k4_loop

.Lp_k1:
    /* horizontal sums of ymm0 -> xmm0, ymm1 -> xmm1 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    cmp     %rsi, %rbx
    jae     .Lp_store

.Lp_k1_loop:
    vmovsd  (%r10,%rbx,8), %xmm4
    vmovsd  (%r12,%rbx,8), %xmm6
    vmovsd  (%r15,%rbx,8), %xmm8
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm1, %xmm1
    inc     %rbx
    cmp     %rsi, %rbx
    jb      .Lp_k1_loop

.Lp_store:
    /* C[i*n+j]   = beta*C + alpha*dot0
       C[i*n+j+1] = beta*C + alpha*dot1 */
    vunpcklpd %xmm1, %xmm0, %xmm0     /* [dot0, dot1] */
    vmovupd (%r11,%r13,8), %xmm2
    vmulpd  %xmm15, %xmm2, %xmm2
    vmulpd  %xmm14, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vmovupd %xmm0, (%r11,%r13,8)

    add     $2, %r13
    lea     (%r15,%r8), %r12          /* Aj += 2*m*8 */
    jmp     .Lj_pair_check

.Lj_single_check:
    /* loop over remaining single j while j <= i */
    cmp     %r14, %r13
    jg      .Lj_end                   /* j > i -> done */

    /* ===== single j ===== */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2

    xor     %rbx, %rbx
    mov     %rsi, %rax
    and     $-8, %rax
    je      .Ls_k4

.Ls_k8:
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd 32(%r10,%rbx,8), %ymm5
    vmovupd (%r12,%rbx,8), %ymm6
    vmovupd 32(%r12,%rbx,8), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm2, %ymm2
    add     $8, %rbx
    cmp     %rax, %rbx
    jb      .Ls_k8

.Ls_k4:
    vaddpd  %ymm2, %ymm0, %ymm0
    mov     %rsi, %rax
    and     $-4, %rax
    cmp     %rax, %rbx
    jae     .Ls_k1

.Ls_k4_loop:
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd (%r12,%rbx,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      .Ls_k4_loop

.Ls_k1:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    cmp     %rsi, %rbx
    jae     .Ls_store

.Ls_k1_loop:
    vmovsd  (%r10,%rbx,8), %xmm4
    vmovsd  (%r12,%rbx,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    inc     %rbx
    cmp     %rsi, %rbx
    jb      .Ls_k1_loop

.Ls_store:
    vmovsd  (%r11,%r13,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r13,8)

    add     $1, %r13
    add     %r8, %r12
    jmp     .Lj_single_check

.Lj_end:
    /* advance i */
    inc     %r9
    add     %r8, %r10                 /* Ai += m*8 */
    lea     (%r11,%rdi,8), %r11       /* Ci += n*8 */
    cmp     %rdi, %r9
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
