    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
     * r9=E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F,
     * 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
     */
    
    movq    %rdi, %r10        /* ni */
    movq    %rsi, %r11        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* nl */
    movq    %r8,  %r14        /* nm */

    /* Step 1: Compute E = A * B  (ni x nj) */
    xorq    %r15, %r15        /* i = 0 */
.L_E_i:
    cmpq    %r10, %r15
    jge     .L_after_E
    xorq    %rbx, %rbx        /* j = 0 */
.L_E_j:
    cmpq    %r11, %rbx
    jge     .L_E_next_i
    /* compute dot product for E[i][j] */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax        /* k = 0 */
.L_E_k:
    cmpq    %r12, %rax
    jge     .L_E_store
    /* A[i*nk + k] */
    movq    %r15, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    movsd   16(%rbp,%rdx,8), %xmm1
    /* B[k*nj + j] */
    movq    %rax, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    movsd   24(%rbp,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_E_k
.L_E_store:
    /* store E[i*nj + j] into r9 */
    movq    %r15, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, (%r9,%rdx,8)
    incq    %rbx
    jmp     .L_E_j
.L_E_next_i:
    incq    %r15
    jmp     .L_E_i
.L_after_E:

    /* Step 2: Compute F = C * D  (nj x nl) */
    xorq    %r15, %r15        /* i = 0 */
.L_F_i:
    cmpq    %r11, %r15
    jge     .L_after_F
    xorq    %rbx, %rbx        /* j = 0 */
.L_F_j:
    cmpq    %r13, %rbx
    jge     .L_F_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax        /* m = 0 */
.L_F_m:
    cmpq    %r14, %rax
    jge     .L_F_store
    /* C[i*nm + m] */
    movq    %r15, %rdx
    imulq   %r14, %rdx
    addq    %rax, %rdx
    movsd   40(%rbp,%rdx,8), %xmm1
    /* D[m*nl + j] */
    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    movsd   48(%rbp,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_F_m
.L_F_store:
    /* store F[i*nl + j] into 32(%rbp) = F */
    movq    %r15, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, 32(%rbp,%rdx,8)
    incq    %rbx
    jmp     .L_F_j
.L_F_next_i:
    incq    %r15
    jmp     .L_F_i
.L_after_F:

    /* Step 3: G = E * F  (ni x nl) */
    xorq    %r15, %r15        /* i = 0 */
.L_G_i:
    cmpq    %r10, %r15
    jge     .done
    xorq    %rbx, %rbx        /* j = 0 */
.L_G_j:
    cmpq    %r13, %rbx
    jge     .L_G_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax        /* k = 0 */
.L_G_k:
    cmpq    %r11, %rax
    jge     .L_G_store
    /* E[i*nj + k] */
    movq    %r15, %rdx
    imulq   %r11, %rdx
    addq    %rax, %rdx
    movsd   (%r9,%rdx,8), %xmm1
    /* F[k*nl + j] */
    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    movsd   32(%rbp,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_G_k
.L_G_store:
    /* store G[i*nl + j] into 56(%rbp) = G */
    movq    %r15, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, 56(%rbp,%rdx,8)
    incq    %rbx
    jmp     .L_G_j
.L_G_next_i:
    incq    %r15
    jmp     .L_G_i

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
