/* mm3 implementation */
.globl mm3
.text

mm3:
    /* Standard function prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* Store integer arguments */
    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */
    movq    %r8,  %r15          /* nm */

    /* Load pointers from stack */
    movq    16(%rbp), %rax      /* E */
    movq    %rax, -48(%rbp)
    movq    24(%rbp), %rax      /* A */
    movq    %rax, -56(%rbp)
    movq    32(%rbp), %rax      /* B */
    movq    %rax, -64(%rbp)
    movq    40(%rbp), %rax      /* F */
    movq    %rax, -72(%rbp)
    movq    48(%rbp), %rax      /* C */
    movq    %rax, -80(%rbp)
    movq    56(%rbp), %rax      /* D */
    movq    %rax, -88(%rbp)
    movq    64(%rbp), %rax      /* G */
    movq    %rax, -96(%rbp)

    /* ------------------------------------------------------------ */
    /* E = A * B   (ni x nj)  (A: ni x nk, B: nk x nj)             */
    /* ------------------------------------------------------------ */
    xorl    %r8d, %r8d          /* i = 0 */
.L1_outer:
    cmpq    %rbx, %r8
    jge     .L1_done
    xorl    %r9d, %r9d          /* j = 0 */
.L1_inner_j:
    cmpq    %r12, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0        /* sum = 0.0 */
    xorl    %r10d, %r10d        /* k = 0 */
.L1_inner_k:
    cmpq    %r13, %r10
    jge     .L1_store
    /* A[i*nk + k] */
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movq    -56(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm1
    /* B[k*nj + j] */
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movq    -64(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L1_inner_k
.L1_store:
    /* E[i*nj + j] = sum */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movq    -48(%rbp), %rdi
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %r9
    jmp     .L1_inner_j
.L1_next_i:
    incq    %r8
    jmp     .L1_outer
.L1_done:

    /* ------------------------------------------------------------ */
    /* F = C * D   (nj x nl)  (C: nj x nm, D: nm x nl)             */
    /* ------------------------------------------------------------ */
    xorl    %r8d, %r8d          /* i = 0 */
.L2_outer:
    cmpq    %r12, %r8           /* nj */
    jge     .L2_done
    xorl    %r9d, %r9d          /* j = 0 */
.L2_inner_j:
    cmpq    %r14, %r9           /* nl */
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0        /* sum = 0.0 */
    xorl    %r10d, %r10d        /* k = 0 */
.L2_inner_k:
    cmpq    %r15, %r10          /* nm */
    jge     .L2_store
    /* C[i*nm + k] */
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r10, %rax
    movq    -80(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm1
    /* D[k*nl + j] */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movq    -88(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L2_inner_k
.L2_store:
    /* F[i*nl + j] = sum */
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movq    -72(%rbp), %rdi
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %r9
    jmp     .L2_inner_j
.L2_next_i:
    incq    %r8
    jmp     .L2_outer
.L2_done:

    /* ------------------------------------------------------------ */
    /* G = E * F   (ni x nl)  (E: ni x nj, F: nj x nl)             */
    /* ------------------------------------------------------------ */
    xorl    %r8d, %r8d          /* i = 0 */
.L3_outer:
    cmpq    %rbx, %r8           /* ni */
    jge     .L3_done
    xorl    %r9d, %r9d          /* j = 0 */
.L3_inner_j:
    cmpq    %r14, %r9           /* nl */
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0        /* sum = 0.0 */
    xorl    %r10d, %r10d        /* k = 0 */
.L3_inner_k:
    cmpq    %r12, %r10          /* nj */
    jge     .L3_store
    /* E[i*nj + k] */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    movq    -48(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm1
    /* F[k*nl + j] */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movq    -72(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L3_inner_k
.L3_store:
    /* G[i*nl + j] = sum */
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movq    -96(%rbp), %rdi
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %r9
    jmp     .L3_inner_j
.L3_next_i:
    incq    %r8
    jmp     .L3_outer
.L3_done:

    /* Epilogue */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
