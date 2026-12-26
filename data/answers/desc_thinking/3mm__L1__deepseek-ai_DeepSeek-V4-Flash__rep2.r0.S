    .text
    .globl mm3
    .type mm3, @function

/* 
void mm3(long ni, long nj, long nk, long nl, long nm, 
         double *E, const double *A, const double *B, 
         double *F, const double *C, const double *D, double *G)
*/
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
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
       r9 = E, 8(rbp) = A, 16(rbp) = B, 24(rbp) = F, 32(rbp) = C, 40(rbp) = D, 48(rbp) = G
    */

    movq    %rdi, %r10          /* ni */
    movq    %rsi, %r11          /* nj */
    movq    %rdx, %r12          /* nk */
    movq    %rcx, %r13          /* nl */
    movq    %r8,  %r14          /* nm */

    /* Calculate E matrix: E[i][j] = sum_k A[i][k]*B[k][j] */
    /* Loop structure: i (0..ni-1), j (0..nj-1), k (0..nk-1) */

    /* Use r15 as index for i, rbx for j */
    xorl    %r15d, %r15d       /* i = 0 */
.L_i_loop_E:
    cmpq    %r10, %r15
    jge     .L_finish_E

    xorl    %ebx, %ebx         /* j = 0 */
.L_j_loop_E:
    cmpq    %r11, %rbx
    jge     .L_next_i_E

    /* Compute E[i][j] */
    /* Get pointers: A_row = A + i*nk, B_col = B + j */
    movq    8(%rbp), %rax      /* A */
    movq    16(%rbp), %rcx     /* B */
    imulq   %r12, %r15, %rdx   /* i*nk */
    leaq    (%rax,%rdx,8), %r8 /* A_row */

    /* dot product */
    xorps   %xmm0, %xmm0       /* sum = 0 */
    xorl    %edx, %edx         /* k = 0 */

.L_k_loop_E:
    cmpq    %r12, %rdx
    jge     .L_store_E

    movsd   (%r8,%rdx,8), %xmm1   /* A[i][k] */
    movsd   (%rcx,%rbx,8), %xmm2   /* B[k][j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    /* next B element: B + (k*nj + j)*8 */
    movq    %rcx, %rax
    imulq   %r11, %rdx, %rsi
    addq    %rbx, %rsi
    leaq    (%rax,%rsi,8), %rcx

    incq    %rdx
    jmp     .L_k_loop_E

.L_store_E:
    /* store E[i][j] */
    movq    %r9, %rax
    imulq   %r11, %r15, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %rbx
    jmp     .L_j_loop_E

.L_next_i_E:
    incq    %r15
    jmp     .L_i_loop_E

.L_finish_E:

    /* Calculate F matrix: F[i][j] = sum_k C[i][k]*D[k][j] */
    /* C is nj x nm, D is nm x nl */
    
    movq    32(%rbp), %r9      /* F */
    movq    40(%rbp), %rax     /* C */
    movq    40(%rbp), %rcx     /* save C pointer for later */
    movq    48(%rbp), %rdx     /* D */

    /* Loop i (0..nj-1), j (0..nl-1), k (0..nm-1) */
    xorl    %r15d, %r15d       /* i = 0 */
.L_i_loop_F:
    cmpq    %r11, %r15         /* nj */
    jge     .L_finish_F

    xorl    %ebx, %ebx         /* j = 0 */
.L_j_loop_F:
    cmpq    %r13, %rbx         /* nl */
    jge     .L_next_i_F

    /* Compute F[i][j] */
    /* C_row = C + i*nm, D_col = D + j */
    movq    %rcx, %r8          /* C */
    imulq   %r14, %r15, %rdx   /* i*nm */
    leaq    (%r8,%rdx,8), %r8  /* C_row */

    /* dot product */
    xorps   %xmm0, %xmm0
    xorl    %edx, %edx         /* k = 0 */

.L_k_loop_F:
    cmpq    %r14, %rdx
    jge     .L_store_F

    movsd   (%r8,%rdx,8), %xmm1   /* C[i][k] */
    movsd   (%rdx,%rbx,8), %xmm2   /* D[k][j] (wrong indexing, need fix) */
    /* Correct D indexing: D[k*nl + j] */
    /* compute address: (rdx * nl + rbx) * 8 */
    movq    %rdx, %rsi
    imulq   %r13, %rsi
    addq    %rbx, %rsi
    movsd   (%rdx,%rsi,8), %xmm2   /* D[k*nl + j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_k_loop_F

.L_store_F:
    /* store F[i][j] */
    movq    %r9, %rax
    imulq   %r13, %r15, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %rbx
    jmp     .L_j_loop_F

.L_next_i_F:
    incq    %r15
    jmp     .L_i_loop_F

.L_finish_F:

    /* Calculate G = E * F */
    /* E is ni x nj, F is nj x nl, G is ni x nl */

    movq    48(%rbp), %rax     /* G */
    movq    %r9, %r8           /* save F pointer */
    movq    %r9, %rcx          /* F */
    movq    %r9, %rdx          /* will use F later */

    /* Loop i (0..ni-1), j (0..nl-1), k (0..nj-1) */
    xorl    %r15d, %r15d       /* i = 0 */
.L_i_loop_G:
    cmpq    %r10, %r15
    jge     .L_done

    xorl    %ebx, %ebx         /* j = 0 */
.L_j_loop_G:
    cmpq    %r13, %rbx
    jge     .L_next_i_G

    /* dot product with E[i][k] * F[k][j] */
    /* E row: E + i*nj, F col: F + k*nl + j */
    movq    %r9, %r8           /* E */
    movq    %rcx, %rdx         /* F */
    imulq   %r11, %r15, %rsi   /* i*nj */
    leaq    (%r8,%rsi,8), %r8  /* E_row */

    xorps   %xmm0, %xmm0
    xorl    %edx, %edx         /* k = 0 */

.L_k_loop_G:
    cmpq    %r11, %rdx
    jge     .L_store_G

    movsd   (%r8,%rdx,8), %xmm1   /* E[i][k] */
    /* F[k][j] address = F + (k*nl + j)*8 */
    movq    %rdx, %rsi
    imulq   %r13, %rsi
    addq    %rbx, %rsi
    movsd   (%rcx,%rsi,8), %xmm2   /* F[k][j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_k_loop_G

.L_store_G:
    /* store G[i][j] */
    movq    48(%rbp), %rax
    imulq   %r13, %r15, %rdx
    addq    %rbx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %rbx
    jmp     .L_j_loop_G

.L_next_i_G:
    incq    %r15
    jmp     .L_i_loop_G

.L_done:

    /* Cleanup */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
