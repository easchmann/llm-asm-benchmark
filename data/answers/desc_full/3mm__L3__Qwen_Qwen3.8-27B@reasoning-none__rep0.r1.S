    .file   "mm3.S"
    .globl  mm3
    .text
    .p2align 4
    .type   mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V AMD64 ABI:
 *   %rdi = ni
 *   %rsi = nj
 *   %rdx = nk
 *   %rcx = nl
 *   %r8  = nm
 *   %r9  = E
 *   stack: A, B, F, C, D, G
 *
 * Computes: G = (A*B) * (C*D)
 *   A is ni x nk, B is nk x nj -> E = A*B is ni x nj
 *   C is nj x nm, D is nm x nl -> F = C*D is nj x nl
 *   G = E*F is ni x nl
 *
 * All row-major. E and F are scratch space.
 */
mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11
    sub    $8, %rsp            /* align to 16 bytes (16*8=128 bytes total frame) */
    mov    %rsp, %rbp

    /* Save dimensions in callee-saved registers */
    mov    %rdi, %r12         /* r12 = ni */
    mov    %rsi, %r13         /* r13 = nj */
    mov    %rdx, %r14         /* r14 = nk */
    mov    %rcx, %r15         /* r15 = nl */
    mov    %r8,  %rbx         /* rbx = nm */

    /* Save pointers */
    mov    %r9,  %r10         /* r10 = E */
    /* Stack layout (rbp-relative, rbp = rsp after sub):
       rbp-8  : padding
       rbp-16 : saved r11
       rbp-24 : saved r10
       rbp-32 : saved r15
       rbp-40 : saved r14
       rbp-48 : saved r13
       rbp-56 : saved r12
       rbp-64 : saved rbx
       rbp-72 : saved rbp
       rbp-80 : return address
       rbp-88 : A
       rbp-96 : B
       rbp-104: F
       rbp-112: C
       rbp-120: D
       rbp-128: G
    */
    mov    -88(%rbp), %r11     /* r11 = A */
    mov    -96(%rbp), %rcx     /* rcx = B (use rcx as temp for B, reload as needed) */
    mov    -104(%rbp), %r8     /* r8 = F */
    mov    -112(%rbp), %rdx    /* rdx = C (use rdx as temp for C, reload as needed) */
    mov    -120(%rbp), %rsi    /* rsi = D (use rsi as temp for D, reload as needed) */
    mov    -128(%rbp), %rdi    /* rdi = G */

    /*
     * Register allocation for loops:
     *   r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm (dims, preserved)
     *   r10 = E, r11 = A (pointers, preserved)
     *   r8  = F, rdi = G (pointers, preserved)
     *   rcx = B pointer (preserved)
     *   rdx = C pointer (preserved)
     *   rsi = D pointer (preserved)
     *   rax = loop counter i (or general)
     *   r9  = loop counter j (or general)
     *   For k loop, we'll use r11 temporarily? No, r11 = A.
     *
     * Let me use:
     *   i loop: rax
     *   j loop: r9
     *   k loop: r11 temporarily, but r11 = A...
     *
     * Better: use rax for i, r9 for j, and for k use a register we can spare.
     * Actually, let me just use rax, rcx, rdx for the three loops and reload pointers as needed.
     * But I need to preserve B, C, D pointers across loops.
     *
     * Simplest: reload B, C, D from stack each time we need them in the inner loop.
     * Use rax = i, rcx = j, rdx = k for loops.
     */

    /* ============================================ */
    /* Step 1: E = A * B  (ni x nj = (ni x nk) * (nk x nj)) */
    /* ============================================ */

    /* i = 0 */
    mov    $0, %rax           /* i */
.L_e_i:
    cmp    %r12, %rax
    jae    .L_e_done

    /* j = 0 */
    mov    $0, %rcx           /* j */
.L_e_j:
    cmp    %r13, %rcx
    jae    .L_e_next_i

    /* k = 0, acc = 0.0 */
    mov    $0, %rdx           /* k */
    xorpd  %xmm0, %xmm0      /* acc */
.L_e_k:
    cmp    %r14, %rdx
    jae    .L_e_store

    /* acc += A[i][k] * B[k][j] */
    /* A[i][k] = A + i*nk + k */
    mov    %rax, %rsi
    imul   %r14, %rsi         /* i * nk */
    add    %rdx, %rsi         /* + k */
    add    %r11, %rsi         /* A + offset */
    movsd  (%rsi), %xmm1

    /* B[k][j] = B + k*nj + j */
    mov    -96(%rbp), %rsi    /* B ptr */
    mov    %rdx, %rdi
    imul   %r13, %rdi         /* k * nj */
    add    %rcx, %rdi         /* + j */
    add    %rsi, %rdi
    movsd  (%rdi), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdx
    jmp    .L_e_k

.L_e_store:
    /* E[i][j] = E + i*nj + j */
    mov    %rax, %rsi
    imul   %r13, %rsi
    add    %rcx, %rsi
    add    %r10, %rsi
    movsd  %xmm0, (%rsi)

    inc    %rcx
    jmp    .L_e_j

.L_e_next_i:
    inc    %rax
    jmp    .L_e_i

.L_e_done:

    /* ============================================ */
    /* Step 2: F = C * D  (nj x nl = (nj x nm) * (nm x nl)) */
    /* ============================================ */

    mov    $0, %rax           /* i */
.L_f_i:
    cmp    %r13, %rax
    jae    .L_f_done

    mov    $0, %rcx           /* j */
.L_f_j:
    cmp    %r15, %rcx
    jae    .L_f_next_i

    mov    $0, %rdx           /* k */
    xorpd  %xmm0, %xmm0
.L_f_k:
    cmp    %rbx, %rdx
    jae    .L_f_store

    /* C[i][k] = C + i*nm + k */
    mov    -112(%rbp), %rsi   /* C ptr */
    mov    %rax, %rdi
    imul   %rbx, %rdi         /* i * nm */
    add    %rdx, %rdi         /* + k */
    add    %rsi, %rdi
    movsd  (%rdi), %xmm1

    /* D[k][j] = D + k*nl + j */
    mov    -120(%rbp), %rsi   /* D ptr */
    mov    %rdx, %rdi
    imul   %r15, %rdi         /* k * nl */
    add    %rcx, %rdi         /* + j */
    add    %rsi, %rdi
    movsd  (%rdi), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdx
    jmp    .L_f_k

.L_f_store:
    /* F[i][j] = F + i*nl + j */
    mov    %rax, %rsi
    imul   %r15, %rsi
    add    %rcx, %rsi
    add    %r8, %rsi          /* F ptr */
    movsd  %xmm0, (%rsi)

    inc    %rcx
    jmp    .L_f_j

.L_f_next_i:
    inc    %rax
    jmp    .L_f_i

.L_f_done:

    /* ============================================ */
    /* Step 3: G = E * F  (ni x nl = (ni x nj) * (nj x nl)) */
    /* ============================================ */

    mov    $0, %rax           /* i */
.L_g_i:
    cmp    %r12, %rax
    jae    .L_g_done

    mov    $0, %rcx           /* j */
.L_g_j:
    cmp    %r15, %rcx
    jae    .L_g_next_i

    mov    $0, %rdx           /* k */
    xorpd  %xmm0, %xmm0
.L_g_k:
    cmp    %r13, %rdx
    jae    .L_g_store

    /* E[i][k] = E + i*nj + k */
    mov    %rax, %rsi
    imul   %r13, %rsi
    add    %rdx, %rsi
    add    %r10, %rsi         /* E ptr */
    movsd  (%rsi), %xmm1

    /* F[k][j] = F + k*nl + j */
    mov    %rdx, %rsi
    imul   %r15, %rsi
    add    %rcx, %rsi
    add    %r8, %rsi          /* F ptr */
    movsd  (%rsi), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdx
    jmp    .L_g_k

.L_g_store:
    /* G[i][j] = G + i*nl + j */
    mov    %rax, %rsi
    imul   %r15, %rsi
    add    %rcx, %rsi
    add    %rdi, %rsi         /* G ptr */
    movsd  %xmm0, (%rsi)

    inc    %rcx
    jmp    .L_g_j

.L_g_next_i:
    inc    %rax
    jmp    .L_g_i

.L_g_done:

    /* Epilogue */
    leave
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
