/* call-id: 692959 */
    .text
    .globl mm2
    .type   mm2, @function

/* void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   Integer/pointer class args in order: ni, nj, nk, nl, tmp, A, B, C, D
     -> rdi, rsi, rdx, rcx, r8, r9, then stack: B, C, D
   SSE class args: alpha -> xmm0, beta -> xmm1

   After pushq %rbp; movq %rsp,%rbp :
     16(%rbp) = B
     24(%rbp) = C
     32(%rbp) = D

   tmp = alpha * A*B      (ni x nj)
   D   = beta*D + tmp*C   (ni x nl)
*/

    .equ S_NI,    -48
    .equ S_NJ,    -56
    .equ S_NK,    -64
    .equ S_NL,    -72
    .equ S_TMP,   -80
    .equ S_A,     -88
    .equ S_B,     -96
    .equ S_C,    -104
    .equ S_D,    -112
    .equ S_ALPHA,-120
    .equ S_BETA, -128

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    movq    %rdi, S_NI(%rbp)
    movq    %rsi, S_NJ(%rbp)
    movq    %rdx, S_NK(%rbp)
    movq    %rcx, S_NL(%rbp)
    movq    %r8,  S_TMP(%rbp)
    movq    %r9,  S_A(%rbp)

    movq    16(%rbp), %rax          /* B */
    movq    %rax, S_B(%rbp)
    movq    24(%rbp), %rax          /* C */
    movq    %rax, S_C(%rbp)
    movq    32(%rbp), %rax          /* D */
    movq    %rax, S_D(%rbp)

    vmovsd  %xmm0, S_ALPHA(%rbp)
    vmovsd  %xmm1, S_BETA(%rbp)

/* ---------- Phase 1: tmp = alpha * A * B ---------- */
    movq    S_NI(%rbp), %r12        /* i counter */
    movq    S_TMP(%rbp), %r13       /* &tmp[i][0] */
    movq    S_A(%rbp), %r14         /* &A[i][0]   */

P1_row:
    /* zero tmp row */
    movq    S_NJ(%rbp), %rax
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    je      P1_z_tail
P1_z_v:
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jb      P1_z_v
P1_z_tail:
    cmpq    %rax, %rcx
    jae     P1_z_end
P1_z_s:
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jb      P1_z_s
P1_z_end:

    movq    S_NK(%rbp), %r15        /* k counter */
    movq    S_B(%rbp), %rbx         /* &B[k][0]  */
    xorq    %r8, %r8                /* k index into A row */

P1_k:
    vmovsd  (%r14,%r8,8), %xmm1
    vmulsd  S_ALPHA(%rbp), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    S_NJ(%rbp), %rax
    xorq    %rcx, %rcx
    movq    %rax, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    je      P1_j_tail
P1_j_v:
    vmovupd (%rbx,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jb      P1_j_v
P1_j_tail:
    cmpq    %rax, %rcx
    jae     P1_j_end
P1_j_s:
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r13,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jb      P1_j_s
P1_j_end:

    movq    S_NJ(%rbp), %rax
    leaq    (%rbx,%rax,8), %rbx
    incq    %r8
    decq    %r15
    jne     P1_k

    movq    S_NJ(%rbp), %rax
    leaq    (%r13,%rax,8), %r13
    movq    S_NK(%rbp), %rax
    leaq    (%r14,%rax,8), %r14
    decq    %r12
    jne     P1_row

/* ---------- Phase 2: D = beta*D + tmp*C ---------- */
    movq    S_NI(%rbp), %r12
    movq    S_TMP(%rbp), %r13       /* &tmp[i][0] */
    movq    S_D(%rbp), %r14         /* &D[i][0]   */

P2_row:
    vbroadcastsd S_BETA(%rbp), %ymm0
    movq    S_NL(%rbp), %rax
    xorq    %rcx, %rcx
    movq    %rax, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    je      P2_b_tail
P2_b_v:
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jb      P2_b_v
P2_b_tail:
    cmpq    %rax, %rcx
    jae     P2_b_end
P2_b_s:
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jb      P2_b_s
P2_b_end:

    movq    S_NJ(%rbp), %r15        /* j counter */
    movq    S_C(%rbp), %rbx         /* &C[j][0]  */
    xorq    %r8, %r8                /* j index into tmp row */

P2_j:
    vbroadcastsd (%r13,%r8,8), %ymm1

    movq    S_NL(%rbp), %rax
    xorq    %rcx, %rcx
    movq    %rax, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    je      P2_l_tail
P2_l_v:
    vmovupd (%rbx,%rcx,8), %ymm2
    vmovupd (%r14,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jb      P2_l_v
P2_l_tail:
    cmpq    %rax, %rcx
    jae     P2_l_end
P2_l_s:
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jb      P2_l_s
P2_l_end:

    movq    S_NL(%rbp), %rax
    leaq    (%rbx,%rax,8), %rbx
    incq    %r8
    decq    %r15
    jne     P2_j

    movq    S_NJ(%rbp), %rax
    leaq    (%r13,%rax,8), %r13
    movq    S_NL(%rbp), %rax
    leaq    (%r14,%rax,8), %r14
    decq    %r12
    jne     P2_row

    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
