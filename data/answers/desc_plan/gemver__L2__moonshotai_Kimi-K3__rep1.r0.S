/* gemver: A = A + u1 v1^T + u2 v2^T ; x = x + beta A^T y + z ; w = w + alpha A x
 *
 * System V AMD64:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
 *   xmm0 = alpha, xmm1 = beta
 *
 * Leaf function: uses only caller-saved GPRs and xmm/ymm registers.
 * One scratch constant (n & -4) lives in the red zone at [rsp-8].
 * 256-bit AVX main loops (4 doubles/iter), scalar tails, unaligned moves.
 */

    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    /* n4 = n & -4 (loop bound for the 4-wide vector loops), kept in red zone */
    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rax, -8(%rsp)

    /* ---------------- Phase 1: A += u1 v1^T + u2 v2^T ----------------
     * r10 = i, r11 = A row cursor, rax = j
     * rdx = u1 cursor, r8 = u2 cursor, rcx = v1, r9 = v2
     */
    xorl    %r10d, %r10d
    movq    %rsi, %r11
.Lp1_outer:
    cmpq    %rdi, %r10
    jge     .Lp1_done
    vbroadcastsd (%rdx), %ymm2        /* u1[i] */
    vbroadcastsd (%r8), %ymm3         /* u2[i] */
    xorl    %eax, %eax
.Lp1_vec:                             /* 4 columns at a time */
    cmpq    -8(%rsp), %rax
    jge     .Lp1_tail
    vmovupd (%r11,%rax,8), %ymm4      /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5       /* u1[i]*v1[j] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5       /* u2[i]*v2[j] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_vec
.Lp1_tail:                            /* remaining 0..3 columns */
    cmpq    %rdi, %rax
    jge     .Lp1_next
    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_tail
.Lp1_next:
    addq    $8, %rdx                  /* next u1 element */
    addq    $8, %r8                   /* next u2 element */
    leaq    (%r11,%rdi,8), %r11       /* next row of A */
    addq    $1, %r10
    jmp     .Lp1_outer
.Lp1_done:

    /* ---------------- Phase 2a: x += beta * A^T y ----------------
     * Row-wise over A: x[i] += beta * A[j][i] * y[j]
     * r10 = j (row), r9 = A row cursor, rax = i (column)
     * rdx = x, rcx = y
     */
    movq    16(%rsp), %rdx            /* x */
    movq    24(%rsp), %rcx            /* y */
    movq    %rsi, %r9
    xorl    %r10d, %r10d
    vbroadcastsd %xmm1, %ymm1         /* beta in all lanes (low lane = beta) */
.Lp2_outer:
    cmpq    %rdi, %r10
    jge     .Lp2_done
    vmovsd  (%rcx,%r10,8), %xmm2      /* y[j] */
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
.Lp2_vec:
    cmpq    -8(%rsp), %rax
    jge     .Lp2_tail
    vmovupd (%r9,%rax,8), %ymm4       /* A[j][i..i+3] */
    vmulpd  %ymm1, %ymm4, %ymm4       /* beta * A */
    vmulpd  %ymm2, %ymm4, %ymm4       /* * y[j] */
    vmovupd (%rdx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %rdi, %rax
    jge     .Lp2_next
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%rdx,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_tail
.Lp2_next:
    leaq    (%r9,%rdi,8), %r9
    addq    $1, %r10
    jmp     .Lp2_outer
.Lp2_done:

    /* ---------------- Phase 2b: x += z ---------------- */
    movq    32(%rsp), %r8             /* z */
    xorl    %eax, %eax
.Lp2b_vec:
    cmpq    -8(%rsp), %rax
    jge     .Lp2b_tail
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lp2b_vec
.Lp2b_tail:
    cmpq    %rdi, %rax
    jge     .Lp3_setup
    vmovsd  (%rdx,%rax,8), %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    addq    $1, %rax
    jmp     .Lp2b_tail

    /* ---------------- Phase 3: w += alpha * A x ----------------
     * r10 = i (row), r9 = A row cursor, rax = j
     * r8 = w, rdx = x (still live from phase 2)
     * ymm3 = dot accumulator
     */
.Lp3_setup:
    movq    8(%rsp), %r8              /* w */
    movq    %rsi, %r9
    xorl    %r10d, %r10d
    vbroadcastsd %xmm0, %ymm1         /* alpha in all lanes (low lane = alpha) */
.Lp3_outer:
    cmpq    %rdi, %r10
    jge     .Lret
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax
.Lp3_vec:
    cmpq    -8(%rsp), %rax
    jge     .Lp3_red
    vmovupd (%r9,%rax,8), %ymm4       /* A[i][j..j+3] */
    vmulpd  %ymm1, %ymm4, %ymm4       /* alpha * A */
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4       /* * x[j] */
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .Lp3_vec
.Lp3_red:                             /* horizontal sum of ymm3 -> xmm3 low */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
.Lp3_tail:
    cmpq    %rdi, %rax
    jge     .Lp3_store
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4       /* alpha * A[i][j] */
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4       /* * x[j] */
    vaddsd  %xmm4, %xmm3, %xmm3
    addq    $1, %rax
    jmp     .Lp3_tail
.Lp3_store:
    vmovsd  (%r8,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3       /* w[i] + alpha*(A x)[i] */
    vmovsd  %xmm3, (%r8,%r10,8)
    leaq    (%r9,%rdi,8), %r9
    addq    $1, %r10
    jmp     .Lp3_outer

.Lret:
    vzeroupper
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
