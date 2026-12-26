    .text
    .globl mm2
    .type  mm2, @function

mm2:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $64, %rsp

    /* Load B, C, D from stack */
    /* After pushes and subq $64: */
    /* B is at 80(%rsp), C at 88(%rsp), D at 96(%rsp) */
    /* Wait, let me recalculate:
       Original stack:
       rbp(8) r12(8) r13(8) r14(8) r15(8) rbx(8) = 48 bytes
       Then subq $64 adds 64 bytes
       So total offset from original rsp: 48 + 64 = 112
       But we're at new rsp. The arguments B, C, D were at old rsp+8, old rsp+16, old rsp+24.
       Old rsp = new rsp + 64 + 48 = new rsp + 112
       So B = new rsp + 112 + 8 = new rsp + 120
       C = new rsp + 112 + 16 = new rsp + 128
       D = new rsp + 112 + 24 = new rsp + 136
    */
    movq    120(%rsp), %r10
    movq    128(%rsp), %r11
    movq    136(%rsp), %r12

    /* Save alpha (xmm0) and beta (xmm1) to stack */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A */
    /* Save original values */
    movq    %rsi, %r13       /* r13 = nj */
    movq    %rdx, %r14       /* r14 = nk */
    movq    %rcx, %r15       /* r15 = nl */

    /* Precompute strides in bytes */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, 16(%rsp)   /* stride_nj = nj*8 */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, 24(%rsp)   /* stride_nk = nk*8 */
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 32(%rsp)   /* stride_nl = nl*8 */

    /* Zero vector for clearing */
    vpxor   %ymm4, %ymm4, %ymm4

    /* Phase 1: tmp = alpha * (A * B) */
    /* Load alpha into ymm0 as broadcast */
    movsd   0(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax       /* rax = i */
.Lp1_i:
    cmpq    %rdi, %rax
    jge     .Lp1_end

    /* A_row = r9 + i * stride_nk */
    movq    24(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r9, %rcx        /* rcx = A_row pointer */

    /* tmp_row = r8 + i * stride_nj */
    movq    16(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r8, %rdx        /* rdx = tmp_row pointer */

    /* Zero tmp[i][0..nj-1] */
    movq    %rdx, %rbx       /* rbx = tmp_row for zeroing */
    movq    %r13, %rax       /* rax = nj (element count) */
.Lz1v:
    movq    %rax, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jg      .Lz1s
    vmovdqu %ymm4, 0(%rbx)
    addq    $32, %rbx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lz1v
    jmp     .Lz1s
.Lz1s:
    testq   %rax, %rax
    jle     .Lz1d
    movq    $0, 0(%rbx)
    addq    $8, %rbx
    decq    %rax
    jmp     .Lz1s
.Lz1d:

    /* k loop */
    xorq    %rbp, %rbp
.Lp1_k:
    movq    %r14, %rax       /* rax = nk */
    cmpq    %rax, %rbp
    jge     .Lp1_k_end

    /* s = alpha * A[i][k] */
    /* A[i][k] = A_row + k * 8 */
    movq    $8, %rax
    imulq   %rbp, %rax
    addq    %rcx, %rax       /* rax = &A[i][k] */
    movsd   0(%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2

    /* B_row = r10 + k * stride_nj */
    movq    16(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r10, %rax       /* rax = B_row pointer */

    /* j loop: accumulate s * B[k][j] into tmp[i][j] */
    movq    %rax, %rbx       /* rbx = B_row */
    movq    %rdx, %r14       /* r14 = tmp_row */
    movq    %r13, %rax       /* rax = nj */
.La1v:
    movq    %rax, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jg      .La1s
    vmulpd  0(%rbx), %ymm2, %ymm3
    vaddpd  0(%r14), %ymm3, %ymm5
    vmovupd %ymm5, 0(%r14)
    addq    $32, %rbx
    addq    $32, %r14
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .La1v
    jmp     .La1s
.La1s:
    testq   %rax, %rax
    jle     .La1d
    movsd   0(%rbx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  0(%r14), %xmm3, %xmm5
    movsd   %xmm5, 0(%r14)
    addq    $8, %rbx
    addq    $8, %r14
    decq    %rax
    jmp     .La1s
.La1d:

    incq    %rbp
    jmp     .Lp1_k
.Lp1_k_end:

    incq    %rax
    jmp     .Lp1_i
.Lp1_end:

    /* Phase 2: D = beta * D + tmp * C */
    /* Load beta into ymm1 as broadcast */
    movsd   8(%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax       /* rax = i */
.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_end

    /* tmp_row = r8 + i * stride_nj */
    movq    16(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r8, %rcx        /* rcx = tmp_row */

    /* D_row = r12 + i * stride_nl */
    movq    32(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r12, %rdx       /* rdx = D_row */

    /* Scale D[i][0..nl-1] by beta */
    movq    %rdx, %rbx       /* rbx = D_row for scaling */
    movq    %r15, %rax       /* rax = nl */
.Lz2v:
    movq    %rax, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jg      .Lz2s
    vmulpd  0(%rbx), %ymm1, %ymm3
    vmovupd %ymm3, 0(%rbx)
    addq    $32, %rbx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lz2v
    jmp     .Lz2s
.Lz2s:
    testq   %rax, %rax
    jle     .Lz2d
    movsd   0(%rbx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, 0(%rbx)
    addq    $8, %rbx
    decq    %rax
    jmp     .Lz2s
.Lz2d:

    /* j loop over nj */
    xorq    %rbp, %rbp
.Lp2_j:
    movq    %r13, %rax       /* rax = nj */
    cmpq    %rax, %rbp
    jge     .Lp2_j_end

    /* t = tmp[i][j] */
    movq    $8, %rax
    imulq   %rbp, %rax
    addq    %rcx, %rax       /* rax = &tmp[i][j] */
    movsd   0(%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row = r11 + j * stride_nl */
    movq    32(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r11, %rax       /* rax = C_row pointer */

    /* l loop: D[i][l] += t * C[j][l] */
    movq    %rax, %rbx       /* rbx = C_row */
    movq    %rdx, %r14       /* r14 = D_row */
    movq    %r15, %rax       /* rax = nl */
.La2v:
    movq    %rax, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jg      .La2s
    vmulpd  0(%rbx), %ymm2, %ymm3
    vaddpd  0(%r14), %ymm3, %ymm5
    vmovupd %ymm5, 0(%r14)
    addq    $32, %rbx
    addq    $32, %r14
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .La2v
    jmp     .La2s
.La2s:
    testq   %rax, %rax
    jle     .La2d
    movsd   0(%rbx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  0(%r14), %xmm3, %xmm5
    movsd   %xmm5, 0(%r14)
    addq    $8, %rbx
    addq    $8, %r14
    decq    %rax
    jmp     .La2s
.La2d:

    incq    %rbp
    jmp     .Lp2_j
.Lp2_j_end:

    incq    %rax
    jmp     .Lp2_i
.Lp2_end:

    vzeroupper
    addq    $64, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size  mm2, .-mm2
