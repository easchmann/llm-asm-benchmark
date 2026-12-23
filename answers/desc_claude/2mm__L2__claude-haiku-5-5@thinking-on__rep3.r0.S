/* mm2.S - D = alpha * A * B * C + beta * D
 *
 * Two passes, using tmp (ni x nj) as scratch:
 *   pass 1: tmp = alpha * (A * B)
 *   pass 2: D   = tmp * C + beta * D
 *
 * SSE2 scalar double-precision only. No calls.
 *
 * Arguments (System V AMD64):
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A,
 *   stack: B, C, D
 *   xmm0=alpha, xmm1=beta
 */

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* After 6 pushes, stack args start at 56(%rsp) */
    mov 56(%rsp), %r10          /* r10 = B */
    mov 64(%rsp), %r11          /* r11 = C */
    mov 72(%rsp), %rbx          /* rbx = D */

    /* ---------- Pass 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ---------- */
    xor %r12, %r12              /* i = 0 */
.L1_i:
    cmp %rdi, %r12
    jge .L1_end

    mov %r12, %rbp              /* rbp = A + i*nk */
    imul %rdx, %rbp
    lea (%r9,%rbp,8), %rbp

    xor %r13, %r13              /* j = 0 */
.L1_j:
    cmp %rsi, %r13
    jge .L1_iend

    xorpd %xmm2, %xmm2          /* acc = 0 */
    xor %r14, %r14              /* k = 0 */
.L1_k:
    cmp %rdx, %r14
    jge .L1_kend

    mov %r14, %rax              /* rax = k*nj + j */
    imul %rsi, %rax
    add %r13, %rax
    movsd (%r10,%rax,8), %xmm4  /* B[k][j] */
    movsd (%rbp,%r14,8), %xmm3  /* A[i][k] */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %r14
    jmp .L1_k
.L1_kend:
    mulsd %xmm0, %xmm2          /* acc *= alpha */

    mov %r12, %rax              /* tmp[i*nj + j] = acc */
    imul %rsi, %rax
    add %r13, %rax
    movsd %xmm2, (%r8,%rax,8)

    inc %r13
    jmp .L1_j
.L1_iend:
    inc %r12
    jmp .L1_i
.L1_end:

    /* ---------- Pass 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l] ---------- */
    xor %r12, %r12              /* i = 0 */
.L2_i:
    cmp %rdi, %r12
    jge .L2_end

    mov %r12, %rbp              /* rbp = tmp + i*nj */
    imul %rsi, %rbp
    lea (%r8,%rbp,8), %rbp

    xor %r13, %r13              /* l = 0 */
.L2_l:
    cmp %rcx, %r13
    jge .L2_iend

    xorpd %xmm2, %xmm2          /* acc = 0 */
    xor %r14, %r14              /* j = 0 */
.L2_j:
    cmp %rsi, %r14
    jge .L2_jend

    mov %r14, %rax              /* rax = j*nl + l */
    imul %rcx, %rax
    add %r13, %rax
    movsd (%r11,%rax,8), %xmm4  /* C[j][l] */
    movsd (%rbp,%r14,8), %xmm3  /* tmp[i][j] */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %r14
    jmp .L2_j
.L2_jend:
    mov %r12, %rax              /* rax = i*nl + l */
    imul %rcx, %rax
    add %r13, %rax
    movsd (%rbx,%rax,8), %xmm5  /* D[i][l] */
    mulsd %xmm1, %xmm5          /* beta * D[i][l] */
    addsd %xmm5, %xmm2
    movsd %xmm2, (%rbx,%rax,8)

    inc %r13
    jmp .L2_l
.L2_iend:
    inc %r12
    jmp .L2_i
.L2_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
