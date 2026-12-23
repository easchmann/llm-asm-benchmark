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
 * r8  = tmp, r9 = A, [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
 *
 * tmp = alpha * A * B      (ni x nj)
 * D   = beta * D + tmp * C (ni x nl)
 */

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* fetch stack arguments (relative to saved rbp) */
    mov     16(%rbp), %r10          /* B */
    mov     24(%rbp), %r11          /* C */
    mov     32(%rbp), %rax          /* D */

    /* stash everything in a small local frame */
    sub     $128, %rsp
    mov     %rdi, -0x08(%rbp)       /* ni  */
    mov     %rsi, -0x10(%rbp)       /* nj  */
    mov     %rdx, -0x18(%rbp)       /* nk  */
    mov     %rcx, -0x20(%rbp)       /* nl  */
    mov     %r8,  -0x28(%rbp)       /* tmp */
    mov     %r9,  -0x30(%rbp)       /* A   */
    mov     %r10, -0x38(%rbp)       /* B   */
    mov     %r11, -0x40(%rbp)       /* C   */
    mov     %rax, -0x48(%rbp)       /* D   */
    vmovsd  %xmm0, -0x50(%rbp)      /* alpha */
    vmovsd  %xmm1, -0x58(%rbp)      /* beta  */

    /* ---------------------------------------------------------------- */
    /* Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]            */
    /*                                                                  */
    /* Row-wise: zero tmp row i, then for each k accumulate             */
    /*     (alpha*A[i][k]) * B[k][*]                                    */
    /* ---------------------------------------------------------------- */

    mov     -0x08(%rbp), %r12       /* i counter = ni */
    mov     -0x28(%rbp), %r13       /* tmp row pointer */
    mov     -0x30(%rbp), %r14       /* A   row pointer */

    /* byte strides */
    mov     -0x10(%rbp), %rax
    shl     $3, %rax
    mov     %rax, -0x60(%rbp)       /* nj*8  (tmp/B row stride) */
    mov     -0x18(%rbp), %rax
    shl     $3, %rax
    mov     %rax, -0x68(%rbp)       /* nk*8  (A row stride) */
    mov     -0x20(%rbp), %rax
    shl     $3, %rax
    mov     %rax, -0x70(%rbp)       /* nl*8  (C/D row stride) */

p1_row:
    /* --- zero tmp row (nj doubles) --- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rbx, %rbx
    mov     -0x10(%rbp), %rcx       /* nj */
    mov     %rcx, %rax
    and     $-4, %rax               /* nj rounded down to multiple of 4 */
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
    mov     -0x18(%rbp), %r15       /* k counter = nk */
    mov     -0x38(%rbp), %r10       /* B row pointer = B */
    xor     %r9, %r9                /* k index (for A[i][k]) */

p1_k:
    /* s = alpha * A[i][k] */
    vmovsd  -0x50(%rbp), %xmm1      /* alpha */
    vmulsd  (%r14,%r9,8), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2       /* ymm2 = s x4 */

    xor     %rbx, %rbx
    mov     -0x10(%rbp), %rcx       /* nj */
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

    add     -0x60(%rbp), %r10       /* B += nj*8 (next k row) */
    add     $1, %r9
    sub     $1, %r15
    jnz     p1_k

    /* next i */
    add     -0x60(%rbp), %r13       /* tmp += nj*8 */
    add     -0x68(%rbp), %r14       /* A   += nk*8 */
    sub     $1, %r12
    jnz     p1_row

    /* ---------------------------------------------------------------- */
    /* Phase 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]     */
    /* ---------------------------------------------------------------- */

    mov     -0x08(%rbp), %r12       /* i counter = ni */
    mov     -0x28(%rbp), %r13       /* tmp row pointer */
    mov     -0x48(%rbp), %r14       /* D   row pointer */

p2_row:
    /* --- scale D row by beta --- */
    vmovsd  -0x58(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm1       /* beta x4 */
    xor     %rbx, %rbx
    mov     -0x20(%rbp), %rcx       /* nl */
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
    mov     -0x10(%rbp), %r15       /* j counter = nj */
    mov     -0x40(%rbp), %r10       /* C row pointer = C */
    xor     %r9, %r9                /* j index */

p2_j:
    vmovsd  (%r13,%r9,8), %xmm1     /* s = tmp[i][j] */
    vbroadcastsd %xmm1, %ymm2

    xor     %rbx, %rbx
    mov     -0x20(%rbp), %rcx       /* nl */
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

    add     -0x70(%rbp), %r10       /* C += nl*8 (next j row) */
    add     $1, %r9
    sub     $1, %r15
    jnz     p2_j

    add     -0x60(%rbp), %r13       /* tmp += nj*8 */
    add     -0x70(%rbp), %r14       /* D   += nl*8 */
    sub     $1, %r12
    jnz     p2_row

    vzeroupper
    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
