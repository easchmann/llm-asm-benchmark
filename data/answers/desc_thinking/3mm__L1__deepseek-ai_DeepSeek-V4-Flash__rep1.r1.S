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
    subq    $16, %rsp

    /* Arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
       r9 = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F,
       32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G
    */
    movq    %rdi, %r10        /* ni */
    movq    %rsi, %r11        /* nj */
    movq    %rdx, %rbx        /* nk */
    movq    %rcx, %r12        /* nl */
    movq    %r8,  %r13        /* nm */
    movq    %r9,  -8(%rbp)    /* save E on stack */

    /* ---- Compute E = A*B (ni x nk) * (nk x nj) ---- */
    movq    -8(%rbp), %r14    /* E */
    movq    8(%rbp), %r15     /* A */
    movq    16(%rbp), %rax    /* B */
    
    xorq    %r8, %r8          /* i = 0 */
.L_loop_i_E:
    cmpq    %r10, %r8
    jge     .L_done_E

    xorq    %r9, %r9          /* j = 0 */
.L_loop_j_E:
    cmpq    %r11, %r9
    jge     .L_next_i_E

    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx        /* k = 0 */

.L_loop_k_E:
    cmpq    %rbx, %rdx
    jge     .L_store_E

    /* A[i][k] */
    movq    %r8, %rcx
    imulq   %rbx, %rcx
    addq    %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm1

    /* B[k][j] */
    movq    %rdx, %rcx
    imulq   %r11, %rcx
    addq    %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_loop_k_E

.L_store_E:
    movq    %r8, %rcx
    imulq   %r11, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r14,%rcx,8)

    incq    %r9
    jmp     .L_loop_j_E

.L_next_i_E:
    incq    %r8
    jmp     .L_loop_i_E

.L_done_E:

    /* ---- Compute F = C*D (nj x nm) * (nm x nl) ---- */
    movq    32(%rbp), %r15   /* C */
    movq    40(%rbp), %rax   /* D */
    movq    24(%rbp), %r14   /* F */

    xorq    %r8, %r8         /* i = 0 (nj rows) */
.L_loop_i_F:
    cmpq    %r11, %r8
    jge     .L_done_F

    xorq    %r9, %r9         /* j = 0 (nl cols) */
.L_loop_j_F:
    cmpq    %r12, %r9
    jge     .L_next_i_F

    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx       /* k = 0 (nm) */

.L_loop_k_F:
    cmpq    %r13, %rdx
    jge     .L_store_F

    /* C[i][k] */
    movq    %r8, %rcx
    imulq   %r13, %rcx
    addq    %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm1

    /* D[k][j] */
    movq    %rdx, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_loop_k_F

.L_store_F:
    movq    %r8, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r14,%rcx,8)

    incq    %r9
    jmp     .L_loop_j_F

.L_next_i_F:
    incq    %r8
    jmp     .L_loop_i_F

.L_done_F:

    /* ---- Compute G = E*F (ni x nj) * (nj x nl) ---- */
    movq    48(%rbp), %r14   /* G */
    movq    -8(%rbp), %r15   /* E */
    movq    24(%rbp), %rax   /* F */

    xorq    %r8, %r8         /* i = 0 */
.L_loop_i_G:
    cmpq    %r10, %r8
    jge     .L_done_G

    xorq    %r9, %r9         /* j = 0 */
.L_loop_j_G:
    cmpq    %r12, %r9
    jge     .L_next_i_G

    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx       /* k = 0 (nj) */

.L_loop_k_G:
    cmpq    %r11, %rdx
    jge     .L_store_G

    /* E[i][k] */
    movq    %r8, %rcx
    imulq   %r11, %rcx
    addq    %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm1

    /* F[k][j] */
    movq    %rdx, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_loop_k_G

.L_store_G:
    movq    %r8, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r14,%rcx,8)

    incq    %r9
    jmp     .L_loop_j_G

.L_next_i_G:
    incq    %r8
    jmp     .L_loop_i_G

.L_done_G:

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
