/*
 * mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *   tmp[ni x nj] = alpha * (A[ni x nk] * B[nk x nj])
 *   D  [ni x nl] = beta  *  D[ni x nl] + tmp[ni x nj] * C[nj x nl]
 *
 * All matrices are row major.  Implemented with SSE2/AVX/AVX2 packed
 * double arithmetic:
 *
 *   - for each row i and each k  :  t = alpha * A[i,k]
 *   - the result row is accumulated in registers as a sum of
 *     t * B[k, j] over k, in increasing k order, so the rounding
 *     results are identical to the reference C code
 *   - the same scheme is used for D = beta*D + tmp*C
 *
 * The columns are processed in panels of 16 (then 4, 2, 1) doubles so
 * that a panel of B (resp. C) of nk*(64..128) bytes stays hot in L2
 * while the rows of A (resp. tmp) are streamed.
 *
 * x86-64 System V AMD64 ABI:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
 *   r8=tmp  r9=A   B=8(%rsp)   C=16(%rsp)   D=24(%rsp)
 */

        .text
        .p2align        4
        .globl          mm2
        .type           mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 48 bytes of pushes: B/C/D moved up by 48 */
        movq    56(%rsp), %rbx                  /* B   */
        movq    64(%rsp), %r12                  /* C   */
        movq    72(%rsp), %r13                  /* D   */
        movq    %r8, %rbp                       /* tmp */

        /* ---------- phase 1 :  tmp = alpha * A * B ---------- */
        /* scratch: rax = k , r8 = tmp row , r10 = j , r11 = A row ,
                     r14 = B ptr , r15 = i counter                    */
        xorl    %r10d, %r10d
L1_j:
        leaq    16(%r10), %rax
        cmpq    %rsi, %rax                      /* j + 16 <= nj ? */
        ja      L1_tail

        /* ---- 16 column panel ---- */
        movq    %rdi, %r15
        movq    %rbp, %r8
        movq    %r9, %r11
L1_i16:
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        leaq    (%rbx,%r10,8), %r14             /* B + j */
        xorl    %eax, %eax
L1_k16:
        vmulsd  (%r11,%rax,8), %xmm0, %xmm4     /* alpha * A[i,k] */
        vbroadcastsd %xmm4, %ymm4
        vmulpd  (%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmulpd  32(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmulpd  64(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm8, %ymm8
        vmulpd  96(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9
        leaq    (%r14,%rsi,8), %r14             /* B row += nj */
        incq    %rax
        cmpq    %rdx, %rax                      /* k < nk ? */
        jb      L1_k16
        vmovupd %ymm6, (%r8,%r10,8)
        vmovupd %ymm7, 32(%r8,%r10,8)
        vmovupd %ymm8, 64(%r8,%r10,8)
        vmovupd %ymm9, 96(%r8,%r10,8)
        leaq    (%r8,%rsi,8), %r8               /* tmp row += nj */
        leaq    (%r11,%rdx,8), %r11             /* A row   += nk */
        decq    %r15
        jnz     L1_i16
        addq    $16, %r10
        jmp     L1_j

L1_tail:
L1_t4:
        movq    %rsi, %rax
        subq    %r10, %rax
        cmpq    $4, %rax
        jb      L1_t2
        /* ---- 4 column panel ---- */
        movq    %rdi, %r15
        movq    %rbp, %r8
        movq    %r9, %r11
L1_i4:
        vxorpd  %ymm6, %ymm6, %ymm6
        leaq    (%rbx,%r10,8), %r14
        xorl    %eax, %eax
L1_k4:
        vmulsd  (%r11,%rax,8), %xmm0, %xmm4
        vbroadcastsd %xmm4, %ymm4
        vmulpd  (%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        leaq    (%r14,%rsi,8), %r14
        incq    %rax
        cmpq    %rdx, %rax
        jb      L1_k4
        vmovupd %ymm6, (%r8,%r10,8)
        leaq    (%r8,%rsi,8), %r8
        leaq    (%r11,%rdx,8), %r11
        decq    %r15
        jnz     L1_i4
        addq    $4, %r10
        jmp     L1_t4
L1_t2:
        movq    %rsi, %rax
        subq    %r10, %rax
        cmpq    $2, %rax
        jb      L1_t1
        /* ---- 2 column panel ---- */
        movq    %rdi, %r15
        movq    %rbp, %r8
        movq    %r9, %r11
L1_i2:
        vxorpd  %xmm6, %xmm6, %xmm6
        leaq    (%rbx,%r10,8), %r14
        xorl    %eax, %eax
L1_k2:
        vmulsd  (%r11,%rax,8), %xmm0, %xmm4
        vbroadcastsd %xmm4, %ymm4
        vmulpd  (%r14), %xmm4, %xmm5
        vaddpd  %xmm5, %xmm6, %xmm6
        leaq    (%r14,%rsi,8), %r14
        incq    %rax
        cmpq    %rdx, %rax
        jb      L1_k2
        vmovupd %xmm6, (%r8,%r10,8)
        leaq    (%r8,%rsi,8), %r8
        leaq    (%r11,%rdx,8), %r11
        decq    %r15
        jnz     L1_i2
        addq    $2, %r10
L1_t1:
        movq    %rsi, %rax
        subq    %r10, %rax
        jz      L1_end
        /* ---- 1 column ---- */
        movq    %rdi, %r15
        movq    %rbp, %r8
        movq    %r9, %r11
L1_i1:
        vxorpd  %xmm6, %xmm6, %xmm6
        leaq    (%rbx,%r10,8), %r14
        xorl    %eax, %eax
L1_k1:
        vmulsd  (%r11,%rax,8), %xmm0, %xmm4
        vmulsd  (%r14), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        leaq    (%r14,%rsi,8), %r14
        incq    %rax
        cmpq    %rdx, %rax
        jb      L1_k1
        vmovsd  %xmm6, (%r8,%r10,8)
        leaq    (%r8,%rsi,8), %r8
        leaq    (%r11,%rdx,8), %r11
        decq    %r15
        jnz     L1_i1
L1_end:

        /* ---------- phase 2 :  D = beta * D + tmp * C ---------- */
        vbroadcastsd %xmm1, %ymm3               /* ymm3 = beta x4 */
        xorl    %r10d, %r10d
L2_j:
        leaq    16(%r10), %rax
        cmpq    %rcx, %rax                      /* j + 16 <= nl ? */
        ja      L2_tail

        /* ---- 16 column panel ---- */
        movq    %rdi, %r15
        movq    %r13, %r8                       /* D row */
        movq    %rbp, %r11                      /* tmp row */
L2_i16:
        vmulpd  (%r8,%r10,8), %ymm3, %ymm6      /* beta * D[i,j..] */
        vmulpd  32(%r8,%r10,8), %ymm3, %ymm7
        vmulpd  64(%r8,%r10,8), %ymm3, %ymm8
        vmulpd  96(%r8,%r10,8), %ymm3, %ymm9
        leaq    (%r12,%r10,8), %r14             /* C + j */
        xorl    %eax, %eax
L2_k16:
        vbroadcastsd (%r11,%rax,8), %ymm4       /* tmp[i,k] x4 */
        vmulpd  (%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmulpd  32(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmulpd  64(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm8, %ymm8
        vmulpd  96(%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9
        leaq    (%r14,%rcx,8), %r14             /* C row += nl */
        incq    %rax
        cmpq    %rsi, %rax                      /* k < nj ? */
        jb      L2_k16
        vmovupd %ymm6, (%r8,%r10,8)
        vmovupd %ymm7, 32(%r8,%r10,8)
        vmovupd %ymm8, 64(%r8,%r10,8)
        vmovupd %ymm9, 96(%r8,%r10,8)
        leaq    (%r8,%rcx,8), %r8               /* D row   += nl */
        leaq    (%r11,%rsi,8), %r11             /* tmp row += nj */
        decq    %r15
        jnz     L2_i16
        addq    $16, %r10
        jmp     L2_j

L2_tail:
L2_t4:
        movq    %rcx, %rax
        subq    %r10, %rax
        cmpq    $4, %rax
        jb      L2_t2
        /* ---- 4 column panel ---- */
        movq    %rdi, %r15
        movq    %r13, %r8
        movq    %rbp, %r11
L2_i4:
        vmulpd  (%r8,%r10,8), %ymm3, %ymm6
        leaq    (%r12,%r10,8), %r14
        xorl    %eax, %eax
L2_k4:
        vbroadcastsd (%r11,%rax,8), %ymm4
        vmulpd  (%r14), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        leaq    (%r14,%rcx,8), %r14
        incq    %rax
        cmpq    %rsi, %rax
        jb      L2_k4
        vmovupd %ymm6, (%r8,%r10,8)
        leaq    (%r8,%rcx,8), %r8
        leaq    (%r11,%rsi,8), %r11
        decq    %r15
        jnz     L2_i4
        addq    $4, %r10
        jmp     L2_t4
L2_t2:
        movq    %rcx, %rax
        subq    %r10, %rax
        cmpq    $2, %rax
        jb      L2_t1
        /* ---- 2 column panel ---- */
        movq    %rdi, %r15
        movq    %r13, %r8
        movq    %rbp, %r11
L2_i2:
        vmulpd  (%r8,%r10,8), %xmm3, %xmm6
        leaq    (%r12,%r10,8), %r14
        xorl    %eax, %eax
L2_k2:
        vbroadcastsd (%r11,%rax,8), %ymm4
        vmulpd  (%r14), %xmm4, %xmm5
        vaddpd  %xmm5, %xmm6, %xmm6
        leaq    (%r14,%rcx,8), %r14
        incq    %rax
        cmpq    %rsi, %rax
        jb      L2_k2
        vmovupd %xmm6, (%r8,%r10,8)
        leaq    (%r8,%rcx,8), %r8
        leaq    (%r11,%rsi,8), %r11
        decq    %r15
        jnz     L2_i2
        addq    $2, %r10
L2_t1:
        movq    %rcx, %rax
        subq    %r10, %rax
        jz      L2_end
        /* ---- 1 column ---- */
        movq    %rdi, %r15
        movq    %r13, %r8
        movq    %rbp, %r11
L2_i1:
        vmulsd  (%r8,%r10,8), %xmm1, %xmm6
        leaq    (%r12,%r10,8), %r14
        xorl    %eax, %eax
L2_k1:
        vmovsd  (%r11,%rax,8), %xmm4
        vmulsd  (%r14), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        leaq    (%r14,%rcx,8), %r14
        incq    %rax
        cmpq    %rsi, %rax
        jb      L2_k1
        vmovsd  %xmm6, (%r8,%r10,8)
        leaq    (%r8,%rcx,8), %r8
        leaq    (%r11,%rsi,8), %r11
        decq    %r15
        jnz     L2_i1
L2_end:

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section        .note.GNU-stack,"",@progbits
