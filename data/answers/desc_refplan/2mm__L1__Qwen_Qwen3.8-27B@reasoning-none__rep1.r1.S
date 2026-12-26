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
    subq    $32, %rsp

    movq    64(%rsp), %r10   /* B */
    movq    72(%rsp), %r11   /* C */
    movq    80(%rsp), %r12   /* D */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A */
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 16(%rsp)   /* stride_tmp = nj*8 */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 24(%rsp)   /* stride_A = nk*8 */
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, 32(%rsp)   /* stride_CD = nl*8 */

    vpxor   %ymm4, %ymm4

    /* Phase 1: tmp = alpha * (A * B) */
    movsd   0(%rsp), %xmm0
    vextractf128 $0, %ymm0, %xmm1
    vmovddup %xmm1, %ymm0

    xorq    %rax, %rax       /* rax = i */
.Lp1_i:
    cmpq    %rdi, %rax
    jge     .Lp1_end

    /* A_row = r9 + i * stride_A */
    movq    24(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r9, %rcx        /* rcx = A_row */

    /* tmp_row = r8 + i * stride_tmp */
    movq    16(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r8, %rdx        /* rdx = tmp_row */
    movq    %rdx, %r13       /* r13 = tmp_row */

    /* Zero tmp[i][0..nj-1] */
    movq    %r13, %rbx
    movq    %rsi, %rax
    andq    $-4, %rax
    shrq    $2, %rax
.Lz1v:
    testq   %rax, %rax
    jle     .Lz1s
    vmovdqu %ymm4, 0(%rbx)
    addq    $32, %rbx
    decq    %rax
    jmp     .Lz1v
.Lz1s:
    movq    %rsi, %rax
    andq    $3, %rax
.Lz1s2:
    testq   %rax, %rax
    jle     .Lz1d
    movq    $0, 0(%rbx)
    addq    $8, %rbx
    decq    %rax
    jmp     .Lz1s2
.Lz1d:

    /* k loop */
    xorq    %rbp, %rbp
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_k_end

    /* s = alpha * A[i][k] */
    leaq    (%rcx, %rbp, 8), %rsi
    movsd   0(%rsi), %xmm2
    vmulpd  %ymm0, %xmm2, %xmm2
    vextractf128 $0, %ymm2, %xmm3
    vmovddup %xmm3, %ymm2

    /* B_row = r10 + k * stride_tmp */
    movq    16(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r10, %rax       /* rax = B_row */
    movq    %rax, %rsi

    /* j loop: accumulate s * B[k][j] into tmp[i][j] */
    movq    %rsi, %rbx       /* rbx = B_row */
    movq    %r13, %rax       /* rax = tmp_row */
    movq    %rsi, %rax       /* Wait, I need nj for the loop. rsi is nj. */
    /* Actually rsi is still nj. Let me use a counter. */
    movq    %rsi, %rax
    andq    $-4, %rax
    shrq    $2, %rax
    movq    %r13, %rbx
    movq    %rsi, %rax       /* rax = nj/4 for vector */
.La1v:
    testq   %rax, %rax
    jle     .La1s
    vmulpd  (%rbx), %ymm2, %ymm3
    vaddpd  %ymm3, 0(%rax), 0(%rax)
    addq    $32, %rbx
    addq    $32, %rax
    decq    %rax
    jmp     .La1v
.La1s:
    movq    %rsi, %rax
    andq    $3, %rax
.La1s2:
    testq   %rax, %rax
    jle     .La1d
    movsd   (%rbx), %xmm3
    vmulpd  %xmm3, %ymm2, %xmm3
    vaddsd  %xmm3, 0(%rax), 0(%rax)
    addq    $8, %rbx
    addq    $8, %rax
    decq    %rax
    jmp     .La1s2
.La1d:

    addq    $8, %rcx
    incq    %rbp
    jmp     .Lp1_k
.Lp1_k_end:

    incq    %rax
    jmp     .Lp1_i
.Lp1_end:

    /* Phase 2: D = beta * D + tmp * C */
    movsd   8(%rsp), %xmm1
    vextractf128 $0, %ymm1, %xmm2
    vmovddup %xmm2, %ymm1

    xorq    %rax, %rax       /* rax = i */
.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_end

    /* tmp_row = r8 + i * stride_tmp */
    movq    16(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r8, %rcx        /* rcx = tmp_row */

    /* D_row = r12 + i * stride_CD */
    movq    32(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r12, %rdx       /* rdx = D_row */
    movq    %rdx, %r13       /* r13 = D_row */

    /* Scale D[i][0..nl-1] by beta */
    movq    %r13, %rbx
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax
.Ls1v:
    testq   %rax, %rax
    jle     .Ls1s
    vmulpd  0(%rbx), %ymm1, 0(%rbx)
    addq    $32, %rbx
    decq    %rax
    jmp     .Ls1v
.Ls1s:
    movq    %rcx, %rax
    andq    $3, %rax
.Ls1s2:
    testq   %rax, %rax
    jle     .Ls1d
    vmulpd  0(%rbx), %ymm1, 0(%rbx)
    addq    $8, %rbx
    decq    %rax
    jmp     .Ls1s2
.Ls1d:

    /* j loop: j = 0 to nj-1 */
    xorq    %rbp, %rbp
.Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_j_end

    /* s = tmp[i][j] */
    leaq    (%rcx, %rbp, 8), %rsi
    movsd   0(%rsi), %xmm2
    vextractf128 $0, %ymm2, %xmm3
    vmovddup %xmm3, %ymm2

    /* C_row = r11 + j * stride_CD */
    movq    32(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r11, %rax       /* rax = C_row */
    movq    %rax, %rsi

    /* l loop: D[i][l] += s * C[j][l] for l = 0 to nl-1 */
    movq    %rsi, %rbx
    movq    %r13, %rax
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax
.Lb1v:
    testq   %rax, %rax
    jle     .Lb1s
    vmulpd  (%rbx), %ymm2, %ymm3
    vaddpd  %ymm3, 0(%rax), 0(%rax)
    addq    $32, %rbx
    addq    $32, %rax
    decq    %rax
    jmp     .Lb1v
.Lb1s:
    movq    %rcx, %rax
    andq    $3, %rax
.Lb1s2:
    testq   %rax, %rax
    jle     .Lb1d
    movsd   (%rbx), %xmm3
    vmulpd  %xmm3, %ymm2, %xmm3
    vaddsd  %xmm3, 0(%rax), 0(%rax)
    addq    $8, %rbx
    addq    $8, %rax
    decq    %rax
    jmp     .Lb1s2
.Lb1d:

    incq    %rbp
    jmp     .Lp2_j
.Lp2_j_end:

    incq    %rax
    jmp     .Lp2_i
.Lp2_end:

    vzeroupper
    addq    $32, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size  mm2, .-mm2
