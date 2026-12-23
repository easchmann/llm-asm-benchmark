    .text
    .globl  gemver
    .type   gemver, @function
/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V AMD64:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   stack at entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 */
gemver:
    mov     8(%rsp), %r10           /* w  */
    mov     16(%rsp), %r11          /* x  */
    mov     24(%rsp), %rax          /* y  */

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     72(%rsp), %r15          /* z (32 + 5*8) */

/* ---------- Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    xor     %ebx, %ebx              /* i = 0 */
.Lp1_i:
    cmp     %rdi, %rbx
    jge     .Lp1_done
    mov     %rbx, %r13
    imul    %rdi, %r13
    lea     (%rsi,%r13,8), %r13     /* &A[i][0] */
    vbroadcastsd (%rdx,%rbx,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%rbx,8),  %ymm3   /* u2[i] */
    xor     %r12d, %r12d            /* j = 0 */
    mov     %rdi, %r14
    and     $-4, %r14               /* vector limit (multiple of 4) */
.Lp1_v:
    cmp     %r14, %r12
    jge     .Lp1_s
    vmovupd (%rcx,%r12,8), %ymm4    /* v1[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r9,%r12,8), %ymm5     /* v2[j..j+3] */
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%r13,%r12,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%r12,8)
    add     $4, %r12
    jmp     .Lp1_v
.Lp1_s:
    cmp     %rdi, %r12
    jge     .Lp1_next
    vmovsd  (%rcx,%r12,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%r12,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%r13,%r12,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%r12,8)
    inc     %r12
    jmp     .Lp1_s
.Lp1_next:
    inc     %rbx
    jmp     .Lp1_i
.Lp1_done:

/* ---------- Phase 2: x[i] = x[i] + beta * A[j][i] * y[j] ---------- */
/* loops interchanged (j outer, i inner) so A is read row-major;
   the per-element accumulation order is unchanged. */
    vbroadcastsd %xmm1, %ymm7       /* beta */
    xor     %ebx, %ebx              /* j = 0 */
.Lp2_j:
    cmp     %rdi, %rbx
    jge     .Lp2_done
    mov     %rbx, %r13
    imul    %rdi, %r13
    lea     (%rsi,%r13,8), %r13     /* &A[j][0] */
    vbroadcastsd (%rax,%rbx,8), %ymm8   /* y[j] */
    xor     %r12d, %r12d            /* i = 0 */
    mov     %rdi, %r14
    and     $-4, %r14
.Lp2_v:
    cmp     %r14, %r12
    jge     .Lp2_s
    vmovupd (%r13,%r12,8), %ymm9    /* A[j][i..i+3] */
    vmulpd  %ymm7, %ymm9, %ymm9     /* beta * A */
    vmulpd  %ymm8, %ymm9, %ymm9     /* * y[j] */
    vmovupd (%r11,%r12,8), %ymm10
    vaddpd  %ymm9, %ymm10, %ymm10
    vmovupd %ymm10, (%r11,%r12,8)
    add     $4, %r12
    jmp     .Lp2_v
.Lp2_s:
    cmp     %rdi, %r12
    jge     .Lp2_next
    vmovsd  (%r13,%r12,8), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vmovsd  (%r11,%r12,8), %xmm10
    vaddsd  %xmm9, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%r12,8)
    inc     %r12
    jmp     .Lp2_s
.Lp2_next:
    inc     %rbx
    jmp     .Lp2_j
.Lp2_done:

/* ---------- Phase 3: x[i] = x[i] + z[i] ---------- */
    xor     %ebx, %ebx              /* i = 0 */
    mov     %rdi, %r14
    and     $-4, %r14
.Lp3_v:
    cmp     %r14, %rbx
    jge     .Lp3_s
    vmovupd (%r11,%rbx,8), %ymm9
    vmovupd (%r15,%rbx,8), %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    vmovupd %ymm9, (%r11,%rbx,8)
    add     $4, %rbx
    jmp     .Lp3_v
.Lp3_s:
    cmp     %rdi, %rbx
    jge     .Lp3_done
    vmovsd  (%r11,%rbx,8), %xmm9
    vaddsd  (%r15,%rbx,8), %xmm9, %xmm9
    vmovsd  %xmm9, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lp3_s
.Lp3_done:

/* ---------- Phase 4: w[i] = w[i] + alpha * A[i][j] * x[j] ---------- */
    xor     %ebx, %ebx              /* i = 0 */
.Lp4_i:
    cmp     %rdi, %rbx
    jge     .Lp4_done
    mov     %rbx, %r13
    imul    %rdi, %r13
    lea     (%rsi,%r13,8), %r13     /* &A[i][0] */
    vmovsd  (%r10,%rbx,8), %xmm9    /* w[i] accumulator */
    xor     %r12d, %r12d            /* j = 0 */
.Lp4_j:
    cmp     %rdi, %r12
    jge     .Lp4_store
    vmovsd  (%r13,%r12,8), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10           /* alpha * A[i][j] */
    vmulsd  (%r11,%r12,8), %xmm10, %xmm10   /* * x[j] */
    vaddsd  %xmm10, %xmm9, %xmm9
    inc     %r12
    jmp     .Lp4_j
.Lp4_store:
    vmovsd  %xmm9, (%r10,%rbx,8)
    inc     %rbx
    jmp     .Lp4_i
.Lp4_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
