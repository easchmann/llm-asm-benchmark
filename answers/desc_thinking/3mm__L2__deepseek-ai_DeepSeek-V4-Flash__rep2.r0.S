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
    subq    $8, %rsp

    /* Arguments:
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
     * r9=E, 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F,
     * 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G
     */
    
    movq    %rdi, %r10        /* ni */
    movq    %rsi, %r11        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* nl */
    movq    %r8,  %r14        /* nm */
    
    /* Step 1: Compute E = A * B  (ni x nj) */
    /* E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j] */
    xorq    %r15, %r15        /* i = 0 */
.L_loop_i:
    cmpq    %r10, %r15
    jge     .L_after_E
    xorq    %rbx, %rbx        /* j = 0 */
.L_loop_j:
    cmpq    %r11, %rbx
    jge     .L_next_i
    /* Compute dot product for E[i][j] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx2, %rcx2      /* k = 0 */
    movq    %r15, %rax
    imulq   %r12, %rax        /* i*nk */
    movq    %rbx, %rsi2
    imulq   %r11, %rsi2       /* not needed actually */
    /* We'll need fresh regs, use r8, r9, etc. Overkill but correct. */
    /* Simpler: scalar initial acc */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_loop_k:
    cmpq    %r12, %rcx2
    jge     .L_store_E
    /* Load A[i*nk + k] */
    movq    %r15, %rdi_tmp
    imulq   %r12, %rdi_tmp
    addq    %rcx2, %rdi_tmp
    movsd   A(%rbp,%rdi_tmp,8), %xmm1
    /* Load B[k*nj + j] */
    movq    %rcx2, %rsi_tmp
    imulq   %r11, %rsi_tmp
    addq    %rbx, %rsi_tmp
    movsd   B(%rbp,%rsi_tmp,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx2
    jmp     .L_loop_k

.L_store_E:
    /* store E[i*nj + j] */
    movq    %r15, %rdi_tmp
    imulq   %r11, %rdi_tmp
    addq    %rbx, %rdi_tmp
    movsd   %xmm0, E(%rbp,%rdi_tmp,8)
    incq    %rbx
    jmp     .L_loop_j
.L_next_i:
    incq    %r15
    jmp     .L_loop_i
.L_after_E:

    /* Step 2: Compute F = C * D  (nj x nl) */
    xorq    %r15, %r15        /* i = 0 */
.L_loop_i2:
    cmpq    %r11, %r15
    jge     .L_after_F
    xorq    %rbx, %rbx        /* j = 0 */
.L_loop_j2:
    cmpq    %r13, %rbx
    jge     .L_next_i2
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx2, %rcx2      /* k = 0 */
.L_loop_k2:
    cmpq    %r14, %rcx2
    jge     .L_store_F
    /* Load C[i*nm + k] */
    movq    %r15, %rdi_tmp
    imulq   %r14, %rdi_tmp
    addq    %rcx2, %rdi_tmp
    movsd   C(%rbp,%rdi_tmp,8), %xmm1
    /* Load D[k*nl + j] */
    movq    %rcx2, %rsi_tmp
    imulq   %r13, %rsi_tmp
    addq    %rbx, %rsi_tmp
    movsd   D(%rbp,%rsi_tmp,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx2
    jmp     .L_loop_k2
.L_store_F:
    movq    %r15, %rdi_tmp
    imulq   %r13, %rdi_tmp
    addq    %rbx, %rdi_tmp
    movsd   %xmm0, F(%rbp,%rdi_tmp,8)
    incq    %rbx
    jmp     .L_loop_j2
.L_next_i2:
    incq    %r15
    jmp     .L_loop_i2
.L_after_F:

    /* Step 3: G = E * F  (ni x nl) */
    xorq    %r15, %r15        /* i = 0 */
.L_loop_i3:
    cmpq    %r10, %r15
    jge     .done
    xorq    %rbx, %rbx        /* j = 0 */
.L_loop_j3:
    cmpq    %r13, %rbx
    jge     .L_next_i3
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx2, %rcx2      /* k = 0 */
.L_loop_k3:
    cmpq    %r11, %rcx2
    jge     .L_store_G
    /* Load E[i*nj + k] */
    movq    %r15, %rdi_tmp
    imulq   %r11, %rdi_tmp
    addq    %rcx2, %rdi_tmp
    movsd   E(%rbp,%rdi_tmp,8), %xmm1
    /* Load F[k*nl + j] */
    movq    %rcx2, %rsi_tmp
    imulq   %r13, %rsi_tmp
    addq    %rbx, %rsi_tmp
    movsd   F(%rbp,%rsi_tmp,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx2
    jmp     .L_loop_k3
.L_store_G:
    movq    %r15, %rdi_tmp
    imulq   %r13, %rdi_tmp
    addq    %rbx, %rdi_tmp
    movsd   %xmm0, G(%rbp,%rdi_tmp,8)
    incq    %rbx
    jmp     .L_loop_j3
.L_next_i3:
    incq    %r15
    jmp     .L_loop_i3

.done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
