    .text
    .globl mm3
    .type mm3, @function

/* void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
   stack: A, B, F, C, D, G

   E = A(ni x nk) * B(nk x nj)
   F = C(nj x nm) * D(nm x nl)
   G = E(ni x nj) * F(nj x nl)                                  */

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    movq    16(%rbp), %r10          /* A */
    movq    24(%rbp), %r11          /* B */
    movq    32(%rbp), %rax          /* F */
    movq    40(%rbp), %rbx          /* C */
    movq    48(%rbp), %r12          /* D */
    movq    56(%rbp), %r13          /* G */

    movq    %rdi,  0(%rsp)          /* ni */
    movq    %rsi,  8(%rsp)          /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */
    movq    %r9,  40(%rsp)          /* E  */
    movq    %r10, 48(%rsp)          /* A  */
    movq    %r11, 56(%rsp)          /* B  */
    movq    %rax, 64(%rsp)          /* F  */
    movq    %rbx, 72(%rsp)          /* C  */
    movq    %r12, 80(%rsp)          /* D  */
    movq    %r13, 88(%rsp)          /* G  */

    /* E = A * B : M=ni K=nk N=nj */
    movq    48(%rsp), %rdi
    movq    56(%rsp), %rsi
    movq    40(%rsp), %rdx
    movq     0(%rsp), %rcx
    movq    16(%rsp), %r8
    movq     8(%rsp), %r9
    call    .Lgemm

    /* F = C * D : M=nj K=nm N=nl */
    movq    72(%rsp), %rdi
    movq    80(%rsp), %rsi
    movq    64(%rsp), %rdx
    movq     8(%rsp), %rcx
    movq    32(%rsp), %r8
    movq    24(%rsp), %r9
    call    .Lgemm

    /* G = E * F : M=ni K=nj N=nl */
    movq    40(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    88(%rsp), %rdx
    movq     0(%rsp), %rcx
    movq     8(%rsp), %r8
    movq    24(%rsp), %r9
    call    .Lgemm

    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ---------------------------------------------------------------
   .Lgemm : dst(M x N) = lhs(M x K) * rhs(K x N), row-major.
   rdi=lhs rsi=rhs rdx=dst rcx=M r8=K r9=N
   Local helper; does not call anything.

   Per output row i: zero the row, then for each k accumulate
   lhs[i][k] * rhs_row(k) into it (AVX, unrolled 16 doubles).
   --------------------------------------------------------------- */
.Lgemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rcx, %rcx
    jle     .Lgemm_done
    testq   %r9, %r9
    jle     .Lgemm_done

    movq    %r9,  %r14              /* N */
    movq    %r8,  %r15              /* K */
    leaq    (,%r14,8), %r12         /* dst/rhs row stride bytes */
    leaq    (,%r15,8), %r13         /* lhs row stride bytes */

    movq    %rdi, %r10              /* lhs row ptr */
    movq    %rdx, %r11              /* dst row ptr */
    movq    %rcx, %rbx              /* row counter */

.Lrow_loop:
    /* zero dst row */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rax
    movq    %r14, %rcx
    subq    $4, %rcx
    jb      .Lzero_tail
.Lzero4:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jnb     .Lzero4
.Lzero_tail:
    addq    $4, %rcx
    jz      .Lzero_end
.Lzero1:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero1
.Lzero_end:

    movq    %rsi, %r8               /* rhs row 0 */
    movq    %r10, %r9               /* &lhs[i][0] */
    movq    %r15, %rcx              /* k = K */

.Lk_loop:
    vbroadcastsd (%r9), %ymm1       /* a = lhs[i][k] */

    movq    %r11, %rax              /* dst cursor */
    movq    %r8,  %rdi              /* rhs cursor */
    movq    %r14, %rdx              /* columns remaining */

    subq    $16, %rdx
    jb      .Lj_8
.Lj_16:
    vmovupd   (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vmovupd 64(%rdi), %ymm4
    vmovupd 96(%rdi), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    (%rax), %ymm2, %ymm2
    vaddpd  32(%rax), %ymm3, %ymm3
    vaddpd  64(%rax), %ymm4, %ymm4
    vaddpd  96(%rax), %ymm5, %ymm5
    vmovupd %ymm2,   (%rax)
    vmovupd %ymm3, 32(%rax)
    vmovupd %ymm4, 64(%rax)
    vmovupd %ymm5, 96(%rax)
    addq    $128, %rdi
    addq    $128, %rax
    subq    $16, %rdx
    jnb     .Lj_16
.Lj_8:
    addq    $16, %rdx
    cmpq    $8, %rdx
    jb      .Lj_4
    vmovupd   (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd    (%rax), %ymm2, %ymm2
    vaddpd  32(%rax), %ymm3, %ymm3
    vmovupd %ymm2,   (%rax)
    vmovupd %ymm3, 32(%rax)
    addq    $64, %rdi
    addq    $64, %rax
    subq    $8, %rdx
.Lj_4:
    cmpq    $4, %rdx
    jb      .Lj_1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rdi
    addq    $32, %rax
    subq    $4, %rdx
.Lj_1:
    testq   %rdx, %rdx
    jz      .Lj_end
.Lj_1_loop:
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rdi
    addq    $8, %rax
    decq    %rdx
    jnz     .Lj_1_loop
.Lj_end:

    addq    %r12, %r8               /* next rhs row */
    addq    $8,   %r9               /* next lhs element */
    decq    %rcx
    jnz     .Lk_loop

    addq    %r13, %r10              /* next lhs row */
    addq    %r12, %r11              /* next dst row */
    decq    %rbx
    jnz     .Lrow_loop

.Lgemm_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
