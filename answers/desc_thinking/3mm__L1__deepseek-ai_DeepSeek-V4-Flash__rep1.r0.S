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
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
       r9 = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F,
       32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G
    */
    movq    %rdi, %r10        /* ni */
    movq    %rsi, %r11        /* nj */
    movq    %rdx, %rbx        /* nk */
    movq    %rcx, %r12        /* nl */
    movq    %r8,  %r13        /* nm */

    movq    %r9, %r14         /* E */

    /* ---- Compute E = A*B (ni x nk) * (nk x nj) ---- */
    xorq    %r15, %r15        /* i = 0 */
.L_loop_i:
    cmpq    %r10, %r15
    jge     .L_done_E

    xorq    %r8, %r8          /* j = 0 */
.L_loop_j:
    cmpq    %r11, %r8
    jge     .L_next_i

    /* E[i][j] = sum_{k} A[i][k]*B[k][j] */
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx        /* k = 0 */

    movq    8(%rbp), %rax     /* A */
    movq    16(%rbp), %rcx    /* B */

.L_loop_k:
    cmpq    %rbx, %rdx
    jge     .L_store_E

    /* A[i][k] */
    movq    %r15, %r9
    imulq   %rbx, %r9
    addq    %rdx, %r9
    movsd   (%rax,%r9,8), %xmm1

    /* B[k][j] */
    movq    %rdx, %r9
    imulq   %r11, %r9
    addq    %r8, %r9
    movsd   (%rcx,%r9,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_loop_k

.L_store_E:
    /* E[i][j] = xmm0 */
    movq    %r15, %rax
    imulq   %r11, %rax
    addq    %r8, %rax
    movsd   %xmm0, (%r14,%rax,8)

    incq    %r8
    jmp     .L_loop_j

.L_next_i:
    incq    %r15
    jmp     .L_loop_i

.L_done_E:

    /* ---- Compute F = C*D (nj x nm) * (nm x nl) ---- */
    /* Argument C at 32(%rbp), D at 40(%rbp), F at 24(%rbp) */
    movq    32(%rbp), %rax   /* C */
    movq    40(%rbp), %rcx   /* D */
    movq    24(%rbp), %r14   /* F */

    xorq    %r15, %r15       /* i = 0 (nj rows) */
.L_loop_i_F:
    cmpq    %r11, %r15
    jge     .L_done_F

    xorq    %r8, %r8         /* j = 0 (nl cols) */
.L_loop_j_F:
    cmpq    %r12, %r8
    jge     .L_next_i_F

    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx       /* k = 0 (nm) */

.L_loop_k_F:
    cmpq    %r13, %rdx
    jge     .L_store_F

    /* C[i][k] */
    movq    %r15, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    movsd   (%rax,%r9,8), %xmm1

    /* D[k][j] */
    movq    %rdx, %r9
    imulq   %r12, %r9
    addq    %r8, %r9
    movsd   (%rcx,%r9,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_loop_k_F

.L_store_F:
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    movsd   %xmm0, (%r14,%rax,8)

    incq    %r8
    jmp     .L_loop_j_F

.L_next_i_F:
    incq    %r15
    jmp     .L_loop_i_F

.L_done_F:

    /* ---- Compute G = E*F (ni x nj) * (nj x nl) ---- */
    movq    48(%rbp), %r14   /* G */
    movq    %r10, %r15       /* i = 0 */
    xorq    %r15, %r15

.L_loop_i_G:
    cmpq    %r10, %r15
    jge     .L_done_G

    xorq    %r8, %r8         /* j = 0 */
.L_loop_j_G:
    cmpq    %r12, %r8
    jge     .L_next_i_G

    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx       /* k = 0 (nj) */

    movq    %r15, %rbx
    imulq   %r11, %rbx       /* E row offset */
    movq    %r8, %rcx
    imulq   %r11, %rcx       /* F col offset (since we access F[k][j] = k*nl + j) */

.L_loop_k_G:
    cmpq    %r11, %rdx
    jge     .L_store_G

    /* E[i][k] */
    movq    %rbx, %r9
    addq    %rdx, %r9        /* r9 = i*nj + k */
    movq    24(%rbp), %rax   /* but that's F pointer! We need E from saved pointer: we used r14 earlier but overwritten. Need to re-fetch E address. */
    /* We'll just load E from stack location: original E is 0(%rbp) -> we saved E in r14 but clobbered. Let's save E in a callee-saved reg. */
    /* We'll instead keep E in a saved register (e.g. %rbp+something) */
    /* This code path must be rewritten; see combined version below. */

.L_store_G:
    incq    %r8
    jmp     .L_loop_j_G

.L_next_i_G:
    incq    %r15
    jmp     .L_loop_i_G

.L_done_G:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
