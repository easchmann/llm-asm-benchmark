    .text
    .globl  gemm
    .type   gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
             double *C, const double *A, const double *B)

   rdi = ni, rsi = nj, rdx = nk
   xmm0 = alpha, xmm1 = beta
   rcx = C, r8 = A, r9 = B
*/

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* keep alpha/beta in high-numbered regs that we manage manually */
    vmovsd  %xmm0, -8(%rbp)         /* alpha spill */
    vbroadcastsd %xmm1, %ymm15      /* beta broadcast */

    mov     %rdi, %r12              /* ni */
    mov     %rsi, %r13              /* nj */
    mov     %rdx, %r14              /* nk */
    mov     %rcx, %rbx              /* C */
    /* r8 = A, r9 = B */

    /* ---------------- Phase 1: C := beta * C ---------------- */
    mov     %r12, %r10              /* row counter i */
    mov     %rbx, %r11              /* row pointer into C */

.Lbeta_row:
    xor     %rax, %rax              /* j = 0 */
    mov     %r13, %rcx
    and     $-4, %rcx               /* nj rounded down to multiple of 4 */
    cmp     $0, %rcx
    je      .Lbeta_tail

.Lbeta_v4:
    vmovupd (%r11,%rax,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lbeta_v4

.Lbeta_tail:
    cmp     %r13, %rax
    jae     .Lbeta_next
.Lbeta_s1:
    vmovsd  (%r11,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lbeta_s1

.Lbeta_next:
    lea     (%r11,%r13,8), %r11     /* next row of C */
    sub     $1, %r10
    jnz     .Lbeta_row

    /* ---------------- Phase 2: C += alpha * A * B ---------------- */
    /* Precompute useful quantities */
    mov     %r13, %r15
    and     $-16, %r15              /* nj rounded down to multiple of 16 */

    mov     %r12, %r10              /* i counter */
    mov     %rbx, %rdi              /* C row pointer */
    mov     %r8,  %rsi              /* A row pointer */

.Li_loop:
    /* inner: for k in 0..nk-1 : s = alpha*A[i][k]; C[i][:] += s * B[k][:] */
    mov     %r14, %r11              /* k counter */
    mov     %r9,  %rdx              /* B row pointer */

.Lk_loop:
    vmovsd  (%rsi), %xmm0           /* A[i][k] */
    vmulsd  -8(%rbp), %xmm0, %xmm0  /* * alpha */
    vbroadcastsd %xmm0, %ymm14      /* s */

    xor     %rax, %rax              /* j = 0 */

    cmp     $0, %r15
    je      .Lj_mid_pre

.Lj16:
    vmovupd   (%rdx,%rax,8), %ymm0
    vmovupd 32(%rdx,%rax,8), %ymm1
    vmovupd 64(%rdx,%rax,8), %ymm2
    vmovupd 96(%rdx,%rax,8), %ymm3

    vmovupd   (%rdi,%rax,8), %ymm4
    vmovupd 32(%rdi,%rax,8), %ymm5
    vmovupd 64(%rdi,%rax,8), %ymm6
    vmovupd 96(%rdi,%rax,8), %ymm7

    vfmadd231pd %ymm14, %ymm0, %ymm4
    vfmadd231pd %ymm14, %ymm1, %ymm5
    vfmadd231pd %ymm14, %ymm2, %ymm6
    vfmadd231pd %ymm14, %ymm3, %ymm7

    vmovupd %ymm4,   (%rdi,%rax,8)
    vmovupd %ymm5, 32(%rdi,%rax,8)
    vmovupd %ymm6, 64(%rdi,%rax,8)
    vmovupd %ymm7, 96(%rdi,%rax,8)

    add     $16, %rax
    cmp     %r15, %rax
    jb      .Lj16

.Lj_mid_pre:
    mov     %r13, %rcx
    and     $-4, %rcx
    cmp     %rcx, %rax
    jae     .Lj_tail_pre

.Lj4:
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%rdi,%rax,8), %ymm4
    vfmadd231pd %ymm14, %ymm0, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lj4

.Lj_tail_pre:
    cmp     %r13, %rax
    jae     .Lk_next

.Lj1:
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%rdi,%rax,8), %xmm4
    vfmadd231sd %xmm14, %xmm0, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lj1

.Lk_next:
    add     $8, %rsi                /* A[i][k+1] */
    lea     (%rdx,%r13,8), %rdx     /* B row k+1 */
    sub     $1, %r11
    jnz     .Lk_loop

    lea     (%rdi,%r13,8), %rdi     /* next C row */
    /* rsi already advanced by nk doubles = next A row */
    sub     $1, %r10
    jnz     .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
