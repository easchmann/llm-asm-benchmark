.section .note.GNU-stack,"",@progbits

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
    subq    $104, %rsp

    movq    %rdi,  0(%rsp)      /* ni */
    movq    %rsi,  8(%rsp)      /* nj */
    movq    %rdx, 16(%rsp)      /* nk */
    movq    %rcx, 24(%rsp)      /* nl */
    movq    %r8,  32(%rsp)      /* nm */
    movq    %r9,  40(%rsp)      /* E  */
    movq    16(%rbp), %rax      /* A  */
    movq    %rax, 48(%rsp)
    movq    24(%rbp), %rax      /* B  */
    movq    %rax, 56(%rsp)
    movq    32(%rbp), %rax      /* F  */
    movq    %rax, 64(%rsp)
    movq    40(%rbp), %rax      /* C  */
    movq    %rax, 72(%rsp)
    movq    48(%rbp), %rax      /* D  */
    movq    %rax, 80(%rsp)
    movq    56(%rbp), %rax      /* G  */
    movq    %rax, 88(%rsp)

    /*============ Phase 1 : E (ni x nj) = A (ni x nk) * B (nk x nj) ============*/
    movq    0(%rsp),  %r12      /* r12 = ni */
    movq    8(%rsp),  %r13      /* r13 = nj */
    movq    16(%rsp), %r14      /* r14 = nk */
    movq    48(%rsp), %r8       /* r8  = A  */
    movq    56(%rsp), %r9       /* r9  = B  */
    movq    40(%rsp), %r10      /* r10 = E  */
    movq    %r13, %r11          /* r11 = nj (B row stride, elements) */

    xorq    %rbx, %rbx          /* i = 0 */
.L1_i:
    cmpq    %r12, %rbx
    jge     .L1_done
    xorq    %r15, %r15          /* j = 0 */
.L1_j:
    cmpq    %r13, %r15
    jge     .L1_i_next

    xorps   %xmm0, %xmm0        /* acc = 0 */
    xorq    %rax, %rax          /* k = 0 */
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    (%r8,%rdx,8), %rsi  /* rsi -> A[i][0] */
    leaq    (%r9,%r15,8), %rdi  /* rdi -> B[0][j] */
.L1_k:
    cmpq    %r14, %rax
    jge     .L1_kend
    movsd   (%rsi,%rax,8), %xmm1   /* A[i][k] */
    movsd   (%rdi), %xmm2          /* B[k][j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    leaq    (%rdi,%r11,8), %rdi
    incq    %rax
    jmp     .L1_k
.L1_kend:
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %r15, %rdx
    movsd   %xmm0, (%r10,%rdx,8)
    incq    %r15
    jmp     .L1_j
.L1_i_next:
    incq    %rbx
    jmp     .L1_i
.L1_done:

    /*============ Phase 2 : F (nj x nl) = C (nj x nm) * D (nm x nl) ============*/
    movq    8(%rsp),  %r12      /* nj */
    movq    24(%rsp), %r13      /* nl */
    movq    32(%rsp), %r14      /* nm */
    movq    72(%rsp), %r8       /* C */
    movq    80(%rsp), %r9       /* D */
    movq    64(%rsp), %r10      /* F */
    movq    %r13, %r11

    xorq    %rbx, %rbx
.L2_i:
    cmpq    %r12, %rbx
    jge     .L2_done
    xorq    %r15, %r15
.L2_j:
    cmpq    %r13, %r15
    jge     .L2_i_next

    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    (%r8,%rdx,8), %rsi
    leaq    (%r9,%r15,8), %rdi
.L2_k:
    cmpq    %r14, %rax
    jge     .L2_kend
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    leaq    (%rdi,%r11,8), %rdi
    incq    %rax
    jmp     .L2_k
.L2_kend:
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %r15, %rdx
    movsd   %xmm0, (%r10,%rdx,8)
    incq    %r15
    jmp     .L2_j
.L2_i_next:
    incq    %rbx
    jmp     .L2_i
.L2_done:

    /*============ Phase 3 : G (ni x nl) = E (ni x nj) * F (nj x nl) ============*/
    movq    0(%rsp),  %r12      /* ni */
    movq    24(%rsp), %r13      /* nl */
    movq    8(%rsp),  %r14      /* nj */
    movq    40(%rsp), %r8       /* E */
    movq    64(%rsp), %r9       /* F */
    movq    88(%rsp), %r10      /* G */
    movq    %r13, %r11

    xorq    %rbx, %rbx
.L3_i:
    cmpq    %r12, %rbx
    jge     .L3_done
    xorq    %r15, %r15
.L3_j:
    cmpq    %r13, %r15
    jge     .L3_i_next

    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    (%r8,%rdx,8), %rsi
    leaq    (%r9,%r15,8), %rdi
.L3_k:
    cmpq    %r14, %rax
    jge     .L3_kend
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    leaq    (%rdi,%r11,8), %rdi
    incq    %rax
    jmp     .L3_k
.L3_kend:
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %r15, %rdx
    movsd   %xmm0, (%r10,%rdx,8)
    incq    %r15
    jmp     .L3_j
.L3_i_next:
    incq    %rbx
    jmp     .L3_i
.L3_done:

    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
