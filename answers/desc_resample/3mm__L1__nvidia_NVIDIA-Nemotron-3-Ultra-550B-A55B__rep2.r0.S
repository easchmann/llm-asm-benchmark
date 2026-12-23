.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers and allocate stack space */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp            /* 96 bytes for saved sizes and pointers */

    /* Save the five size arguments (passed in registers) */
    movq    %rdi, 0(%rsp)        /* ni  */
    movq    %rsi, 8(%rsp)        /* nj  */
    movq    %rdx, 16(%rsp)       /* nk  */
    movq    %rcx, 24(%rsp)       /* nl  */
    movq    %r8,  32(%rsp)       /* nm  */

    /* Load the six pointer arguments from the caller's stack frame.
       Original RSP at entry = current RSP + 96 (our allocation) + 48 (pushed regs) = RSP + 144. */
    movq    152(%rsp), %rax      /* A */
    movq    160(%rsp), %rbx      /* B */
    movq    168(%rsp), %rcx      /* F */
    movq    176(%rsp), %rdx      /* C */
    movq    184(%rsp), %rsi      /* D */
    movq    192(%rsp), %rdi      /* G */
    /* E is in %r9 (6th argument) */

    /* Store all seven pointers into our local stack slots */
    movq    %rax, 40(%rsp)       /* A  */
    movq    %rbx, 48(%rsp)       /* B  */
    movq    %r9,  56(%rsp)       /* E  */
    movq    %rcx, 64(%rsp)       /* F  */
    movq    %rdx, 72(%rsp)       /* C  */
    movq    %rsi, 80(%rsp)       /* D  */
    movq    %rdi, 88(%rsp)       /* G  */

    /* ============================================================
       First multiplication:  E = A * B
       A: ni x nk,  B: nk x nj,  E: ni x nj
       Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1) vectorized by 4.
       ============================================================ */
    movq    40(%rsp), %r8        /* A base */
    movq    48(%rsp), %r9        /* B base */
    movq    56(%rsp), %r10       /* E base */
    movq    0(%rsp),  %r11       /* ni */
    movq    8(%rsp),  %r12       /* nj */
    movq    16(%rsp), %r13       /* nk */

    /* Compute A_end = A + ni*nk*8 */
    movq    %r11, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r8, %rax
    movq    %r8, %r14            /* A_row = A */
    movq    %rax, %r8            /* r8 = A_end */

    /* Compute B_end = B + nk*nj*8 */
    movq    %r13, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %rbx           /* rbx = B_end */

    /* E_row = E */
    movq    %r10, %r15

.loop_i1:
    movq    %r9, %rdx            /* B_row = B */
    movq    %r14, %rcx           /* A_ik_ptr = A_row */

.loop_k1:
    vmovsd  (%rcx), %xmm0        /* load A[i,k] */
    vbroadcastsd %xmm0, %ymm0    /* broadcast to 4 doubles */

    movq    %r15, %rax           /* E_run = E_row */
    movq    %r12, %rsi
    shrq    $2, %rsi             /* rsi = nj/4 */

.loop_j_vec1:
    vmovupd (%rdx), %ymm1        /* load 4 doubles from B */
    vmovupd (%rax), %ymm2        /* load 4 doubles from E */
    vfmadd231pd %ymm0, %ymm1, %ymm2  /* E += A_ik * B */
    vmovupd %ymm2, (%rax)        /* store back to E */
    addq    $32, %rdx
    addq    $32, %rax
    decq    %rsi
    jnz     .loop_j_vec1

    movq    %r12, %rsi
    andq    $3, %rsi             /* remainder = nj % 4 */
    jz      .end_j_rem1

.loop_j_rem1:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rsi
    jnz     .loop_j_rem1

.end_j_rem1:
    addq    $8, %rcx             /* advance A_ik_ptr */
    cmpq    %rbx, %rdx           /* B_row vs B_end */
    jne     .loop_k1

    /* Advance to next row of A and E */
    movq    %r13, %rax
    salq    $3, %rax
    addq    %rax, %r14           /* A_row += nk*8 */
    movq    %r12, %rax
    salq    $3, %rax
    addq    %rax, %r15           /* E_row += nj*8 */
    cmpq    %r8, %r14            /* A_row vs A_end */
    jne     .loop_i1

    /* ============================================================
       Second multiplication:  F = C * D
       C: nj x nm,  D: nm x nl,  F: nj x nl
       Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1) vectorized by 4.
       ============================================================ */
    movq    72(%rsp), %r8        /* C base */
    movq    80(%rsp), %r9        /* D base */
    movq    64(%rsp), %r10       /* F base */
    movq    8(%rsp),  %r11       /* nj */
    movq    32(%rsp), %r12       /* nm */
    movq    24(%rsp), %r13       /* nl */

    /* C_end = C + nj*nm*8 */
    movq    %r11, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r8, %rax
    movq    %r8, %r14            /* C_row = C */
    movq    %rax, %r8            /* r8 = C_end */

    /* D_end = D + nm*nl*8 */
    movq    %r12, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %rbx           /* rbx = D_end */

    /* F_row = F */
    movq    %r10, %r15

.loop_i2:
    movq    %r9, %rdx            /* D_row = D */
    movq    %r14, %rcx           /* C_ik_ptr = C_row */

.loop_k2:
    vmovsd  (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r15, %rax           /* F_run = F_row */
    movq    %r13, %rsi
    shrq    $2, %rsi             /* rsi = nl/4 */

.loop_j_vec2:
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    decq    %rsi
    jnz     .loop_j_vec2

    movq    %r13, %rsi
    andq    $3, %rsi
    jz      .end_j_rem2

.loop_j_rem2:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rsi
    jnz     .loop_j_rem2

.end_j_rem2:
    addq    $8, %rcx
    cmpq    %rbx, %rdx
    jne     .loop_k2

    movq    %r12, %rax
    salq    $3, %rax
    addq    %rax, %r14           /* C_row += nm*8 */
    movq    %r13, %rax
    salq    $3, %rax
    addq    %rax, %r15           /* F_row += nl*8 */
    cmpq    %r8, %r14
    jne     .loop_i2

    /* ============================================================
       Third multiplication:  G = E * F
       E: ni x nj,  F: nj x nl,  G: ni x nl
       Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1) vectorized by 4.
       ============================================================ */
    movq    56(%rsp), %r8        /* E base */
    movq    64(%rsp), %r9        /* F base */
    movq    88(%rsp), %r10       /* G base */
    movq    0(%rsp),  %r11       /* ni */
    movq    8(%rsp),  %r12       /* nj */
    movq    24(%rsp), %r13       /* nl */

    /* E_end = E + ni*nj*8 */
    movq    %r11, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r8, %rax
    movq    %r8, %r14            /* E_row = E */
    movq    %rax, %r8            /* r8 = E_end */

    /* F_end = F + nj*nl*8 */
    movq    %r12, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %rbx           /* rbx = F_end */

    /* G_row = G */
    movq    %r10, %r15

.loop_i3:
    movq    %r9, %rdx            /* F_row = F */
    movq    %r14, %rcx           /* E_ik_ptr = E_row */

.loop_k3:
    vmovsd  (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r15, %rax           /* G_run = G_row */
    movq    %r13, %rsi
    shrq    $2, %rsi             /* rsi = nl/4 */

.loop_j_vec3:
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    decq    %rsi
    jnz     .loop_j_vec3

    movq    %r13, %rsi
    andq    $3, %rsi
    jz      .end_j_rem3

.loop_j_rem3:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rsi
    jnz     .loop_j_rem3

.end_j_rem3:
    addq    $8, %rcx
    cmpq    %rbx, %rdx
    jne     .loop_k3

    movq    %r12, %rax
    salq    $3, %rax
    addq    %rax, %r14           /* E_row += nj*8 */
    movq    %r13, %rax
    salq    $3, %rax
    addq    %rax, %r15           /* G_row += nl*8 */
    cmpq    %r8, %r14
    jne     .loop_i3

    /* Epilogue: restore stack and callee-saved registers */
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
