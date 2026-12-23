    .text
    .globl  mm2
    .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi = ni, rsi = nj, rdx = nk, rcx = nl
 * xmm0 = alpha, xmm1 = beta
 * r8  = tmp, r9 = A, 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 *
 * tmp = alpha * A * B      (ni x nj)
 * D   = beta * D + tmp * C (ni x nl)
 *
 * Local frame layout (all below the saved registers, which occupy
 * rbp-8 .. rbp-40):
 *   -0x60 ni      -0x68 nj      -0x70 nk      -0x78 nl
 *   -0x80 tmp     -0x88 A       -0x90 B       -0x98 C      -0xA0 D
 *   -0xA8 alpha   -0xB0 beta
 *   -0xB8 nj*8    -0xC0 nk*8    -0xC8 nl*8
 */

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $256, %rsp

    /* fetch stack arguments */
    mov     16(%rbp), %r10          /* B */
    mov     24(%rbp), %r11          /* C */
    mov     32(%rbp), %rax          /* D */

    mov     %rdi, -0x60(%rbp)       /* ni  */
    mov     %rsi, -0x68(%rbp)       /* nj  */
    mov     %rdx, -0x70(%rbp)       /* nk  */
    mov     %rcx, -0x78(%rbp)       /* nl  */
    mov     %r8,  -0x80(%rbp)       /* tmp */
    mov     %r9,  -0x88(%rbp)       /* A   */
    mov     %r10, -0x90(%rbp)       /* B   */
    mov     %r11, -0x98(%rbp)       /* C   */
    mov     %rax, -0xA0(%rbp)       /* D   */
    vmovsd  %xmm0, -0xA8(%rbp)      /* alpha */
    vmovsd  %xmm1, -0xB0(%rbp)      /* beta  */

    /* byte strides */
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, -0xB8(%rbp)       /* nj*8  (tmp/B row stride) */
    mov     %rdx, %rax
    shl     $3, %rax
    mov     %rax, -0xC0(%rbp)       /* nk*8  (A row stride) */
    mov     %rcx, %rax
    shl     $3, %rax
    mov     %rax, -0xC8(%rbp)       /* nl*8  (C/D row stride) */

    /* ---------------------------------------------------------------- */
    /* Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]             */
    /* ---------------------------------------------------------------- */

    mov     -0x60(%rbp), %r12       /* i counter = ni */
    mov     -0x80(%rbp), %r13       /* tmp row pointer */
    mov     -0x88(%rbp), %r14       /* A   row pointer */

p1_row:
    /* --- zero tmp row (nj doubles) --- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rbx, %rbx
    mov     -0x68(%rbp), %rcx       /* nj */
    mov     %rcx, %rax
    and     $-4, %rax
    je      p1_zero_tail
p1_zero_v:
    vmovupd %ymm0, (%r13,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      p1_zero_v
p1_zero_tail:
    cmp     %rcx, %rbx
    jae     p1_zero_done
p1_zero_s:
    vmovsd  %xmm0, (%r13,%rbx,8)
    add     $1, %rbx
    cmp     %rcx, %rbx
    jb      p1_zero_s
p1_zero_done:

    /* --- accumulate over k --- */
    mov     -0x70(%rbp), %r15       /* k counter = nk */
    mov     -0x90(%rbp), %r10       /* B row pointer = B */
    xor     %r9, %r9                /* k index */

p1_k:
    /* s = alpha * A[i][k] */
    vmovsd  -0xA8(%rbp), %xmm1      /* alpha */
    vmulsd  (%r14,%r9,8), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2       /* ymm2 = s x4 */

    xor     %rbx, %rbx
    mov     -0x68(%rbp), %rcx       /* nj */
    mov     %rcx, %rax
    and     $-4, %rax
    je      p1_j_tail

p1_j_v:
    vmovupd (%r10,%rbx,8), %ymm3    /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r13,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      p1_j_v

p1_j_tail:
    cmp     %rcx, %rbx
    jae     p1_j_done
p1_j_s:
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r13,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rbx,8)
    add     $1, %rbx
    cmp     %rcx, %rbx
    jb      p1_j_s
p1_j_done:

    add     -0xB8(%rbp), %r10       /* B += nj*8 (next k row) */
    add     $1, %r9
    sub     $1, %r15
    jnz     p1_k

    /* next i */
    add     -0xB8(%rbp), %r13       /* tmp += nj*8 */
    add     -0xC0(%rbp), %r14       /* A   += nk*8 */
    sub     $1, %r12
    jnz     p1_row

    /* ---------------------------------------------------------------- */
    /* Phase 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]      */
    /* ---------------------------------------------------------------- */

    mov     -0x60(%rbp), %r12       /* i counter = ni */
    mov     -0x80(%rbp), %r13       /* tmp row pointer */
    mov     -0xA0(%rbp), %r14       /* D   row pointer */

p2_row:
    /* --- scale D row by beta --- */
    vmovsd  -0xB0(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm1       /* beta x4 */
    xor     %rbx, %rbx
    mov     -0x78(%rbp), %rcx       /* nl */
    mov     %rcx, %rax
    and     $-4, %rax
    je      p2_scale_tail
p2_scale_v:
    vmovupd (%r14,%rbx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      p2_scale_v
p2_scale_tail:
    cmp     %rcx, %rbx
    jae     p2_scale_done
p2_scale_s:
    vmovsd  (%r14,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rbx,8)
    add     $1, %rbx
    cmp     %rcx, %rbx
    jb      p2_scale_s
p2_scale_done:

    /* --- accumulate over j --- */
    mov     -0x68(%rbp), %r15       /* j counter = nj */
    mov     -0x98(%rbp), %r10       /* C row pointer = C */
    xor     %r9, %r9                /* j index */

p2_j:
    vmovsd  (%r13,%r9,8), %xmm1     /* s = tmp[i][j] */
    vbroadcastsd %xmm1, %ymm2

    xor     %rbx, %rbx
    mov     -0x78(%rbp), %rcx       /* nl */
    mov     %rcx, %rax
    and     $-4, %rax
    je      p2_l_tail

p2_l_v:
    vmovupd (%r10,%rbx,8), %ymm3    /* C[j][l..l+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r14,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      p2_l_v

p2_l_tail:
    cmp     %rcx, %rbx
    jae     p2_l_done
p2_l_s:
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r14,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rbx,8)
    add     $1, %rbx
    cmp     %rcx, %rbx
    jb      p2_l_s
p2_l_done:

    add     -0xC8(%rbp), %r10       /* C += nl*8 (next j row) */
    add     $1, %r9
    sub     $1, %r15
    jnz     p2_j

    add     -0xB8(%rbp), %r13       /* tmp += nj*8 */
    add     -0xC8(%rbp), %r14       /* D   += nl*8 */
    sub     $1, %r12
    jnz     p2_row

    vzeroupper
    add     $256, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
