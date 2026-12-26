    .text
    .globl  mm2
    .type   mm2, @function

/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi = ni, rsi = nj, rdx = nk, rcx = nl
 * xmm0 = alpha, xmm1 = beta
 * r8 = tmp, r9 = A
 * stack: B, C, D
 */
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %rbx          /* rbx = B */
    movq    64(%rsp), %r12          /* r12 = C */
    movq    72(%rsp), %r13          /* r13 = D */
    subq    $16, %rsp
    movq    %rcx, (%rsp)            /* save nl (rcx used as scratch) */

    vbroadcastsd %xmm0, %ymm4       /* ymm4 = alpha x4 */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta  x4 */
    vxorpd  %ymm6, %ymm6, %ymm6     /* ymm6 = 0.0  x4 */

    /* ---------------- tmp = alpha * A * B ---------------- */
    xorl    %r10d, %r10d            /* i = 0 */
.L1_i:
    cmpq    %rdi, %r10
    jge     .L1_done
    movq    %r10, %r14              /* r14 = tmpRow = tmp + i*nj*8 */
    imulq   %rsi, %r14
    leaq    (%r8,%r14,8), %r14
    movq    %r10, %r15              /* r15 = Arow = A + i*nk*8 */
    imulq   %rdx, %r15
    leaq    (%r9,%r15,8), %r15

    /* zero tmp[i][0 .. nj-1] */
    xorl    %eax, %eax              /* j = 0 */
.L1_zv:
    leaq    4(%rax), %rcx
    cmpq    %rsi, %rcx
    jg      .L1_zs
    vmovupd %ymm6, (%r14,%rax,8)
    movq    %rcx, %rax
    jmp     .L1_zv
.L1_zs:
    cmpq    %rsi, %rax
    jge     .L1_zd
    movq    $0, (%r14,%rax,8)
    incq    %rax
    jmp     .L1_zs
.L1_zd:
    xorl    %r11d, %r11d            /* k = 0 */
.L1_k:
    cmpq    %rdx, %r11
    jge     .L1_kd
    vbroadcastsd (%r15,%r11,8), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0     /* ymm0 = (alpha * A[i][k]) x4 */
    movq    %r11, %rbp              /* rbp = Brow = B + k*nj*8 */
    imulq   %rsi, %rbp
    leaq    (%rbx,%rbp,8), %rbp
    xorl    %eax, %eax              /* j = 0 */
.L1_jv:
    leaq    4(%rax), %rcx
    cmpq    %rsi, %rcx
    jg      .L1_js
    vmovupd (%rbp,%rax,8), %ymm1    /* B[k][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r14,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    movq    %rcx, %rax
    jmp     .L1_jv
.L1_js:
    cmpq    %rsi, %rax
    jge     .L1_jd
    vmovsd  (%rbp,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r14,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    incq    %rax
    jmp     .L1_js
.L1_jd:
    incq    %r11
    jmp     .L1_k
.L1_kd:
    incq    %r10
    jmp     .L1_i
.L1_done:

    movq    (%rsp), %rcx            /* rcx = nl */

    /* ------------- D = beta * D + tmp * C ------------- */
    xorl    %r10d, %r10d            /* i = 0 */
.L2_i:
    cmpq    %rdi, %r10
    jge     .L2_done
    movq    %r10, %r14              /* r14 = Drow = D + i*nl*8 */
    imulq   %rcx, %r14
    leaq    (%r13,%r14,8), %r14
    movq    %r10, %r15              /* r15 = tmpRow = tmp + i*nj*8 */
    imulq   %rsi, %r15
    leaq    (%r8,%r15,8), %r15

    /* D[i][j] *= beta */
    xorl    %eax, %eax              /* j = 0 */
.L2_sv:
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    jg      .L2_ss
    vmulpd  (%r14,%rax,8), %ymm5, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    movq    %rdx, %rax
    jmp     .L2_sv
.L2_ss:
    cmpq    %rcx, %rax
    jge     .L2_sd
    vmulsd  (%r14,%rax,8), %xmm5, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    incq    %rax
    jmp     .L2_ss
.L2_sd:
    xorl    %r11d, %r11d            /* k = 0 */
.L2_k:
    cmpq    %rsi, %r11
    jge     .L2_kd
    vbroadcastsd (%r15,%r11,8), %ymm0   /* ymm0 = tmp[i][k] x4 */
    movq    %r11, %rbp              /* rbp = Crow = C + k*nl*8 */
    imulq   %rcx, %rbp
    leaq    (%r12,%rbp,8), %rbp
    xorl    %eax, %eax              /* j = 0 */
.L2_jv:
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    jg      .L2_js
    vmovupd (%rbp,%rax,8), %ymm1    /* C[k][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r14,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    movq    %rdx, %rax
    jmp     .L2_jv
.L2_js:
    cmpq    %rcx, %rax
    jge     .L2_jd
    vmovsd  (%rbp,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r14,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    incq    %rax
    jmp     .L2_js
.L2_jd:
    incq    %r11
    jmp     .L2_k
.L2_kd:
    incq    %r10
    jmp     .L2_i
.L2_done:

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
