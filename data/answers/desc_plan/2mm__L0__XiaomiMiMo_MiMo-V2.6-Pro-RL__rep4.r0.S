/* mm2 - tmp = alpha*(A*B); D = beta*D + tmp*C
 * x86-64 SysV, GNU as / AT&T, AVX (256-bit) + SSE2 scalar tails.
 *
 *   A : ni x nk     B : nk x nj     C : nj x nl
 *   tmp : ni x nj   D : ni x nl      (all row-major)
 *
 * Register map (whole function):
 *   r12 = ni, r13 = nj, r14 = nk, r15 = nl
 *   rbx = tmp, rbp = D
 *   0(%rsp) = alpha (spilled), 8(%rsp) = beta (spilled)
 *   72(%rsp) = B, 80(%rsp) = C, 88(%rsp) = D   (original stack args)
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        vmovsd  %xmm0, (%rsp)              /* spill alpha */
        vmovsd  %xmm1, 8(%rsp)             /* spill beta  */

        movq    %rdi, %r12                 /* ni */
        movq    %rsi, %r13                 /* nj */
        movq    %rdx, %r14                 /* nk */
        movq    %rcx, %r15                 /* nl */
        movq    %r8,  %rbx                 /* tmp */
        movq    88(%rsp), %rbp             /* D   */

        /* ================= Pass 1:  tmp = alpha * (A * B) ============ */
        /* rsi = &A[i][0]      r10 = &tmp[i][j]
         * rdx = &B[0][j]      rdi = B base
         * rax = &A[i][k]      r11 = &B[k][j]
         * r8  = columns left  r9 = k down counter   rcx = i down counter
         */
        vbroadcastsd (%rsp), %ymm4         /* ymm4 = alpha (all lanes) */
        movq    72(%rsp), %rdi             /* B */
        movq    %r9, %rsi                  /* &A[i][0] */
        movq    %rbx, %r10                 /* &tmp[i][j] */
        movq    %r12, %rcx                 /* i counter = ni */

.L1_i:
        movq    %rdi, %rdx                 /* &B[0][j]  (j = 0) */
        movq    %r13, %r8                  /* columns left = nj */

.L1_j:
        cmpq    $8, %r8
        jb      .L1_j4

        /* ---- 8-column vector block ---- */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r14, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.L1_k8:
        vbroadcastsd (%rax), %ymm2         /* A[i][k] */
        vmulpd  %ymm4, %ymm2, %ymm2        /* alpha * A[i][k] */
        vmovupd (%r11), %ymm3              /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm3            /* B[k][j+4..j+7] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax                   /* next k: A[i][k+1] */
        leaq    (%r11,%r13,8), %r11        /* next row of B */
        decq    %r9
        jnz     .L1_k8
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        addq    $64, %rdx
        addq    $64, %r10
        subq    $8, %r8
        jmp     .L1_j

.L1_j4:
        cmpq    $4, %r8
        jb      .L1_tail

        /* ---- 4-column vector block ---- */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r14, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
.L1_k4:
        vbroadcastsd (%rax), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%r11,%r13,8), %r11
        decq    %r9
        jnz     .L1_k4
        vmovupd %ymm0, (%r10)
        addq    $32, %rdx
        addq    $32, %r10
        subq    $4, %r8

.L1_tail:
        testq   %r8, %r8
        jz      .L1_nexti

        /* ---- scalar column tail (1 .. 3 columns) ---- */
.L1_tail_col:
        vxorpd  %xmm0, %xmm0, %xmm0        /* tmp[i][j] = 0.0 */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r14, %r9
.L1_tail_k:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rsp), %xmm2, %xmm2       /* alpha * A[i][k] */
        vmulsd  (%r11), %xmm2, %xmm2       /* * B[k][j] */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rax
        leaq    (%r11,%r13,8), %r11
        decq    %r9
        jnz     .L1_tail_k
        vmovsd  %xmm0, (%r10)
        addq    $8, %rdx
        addq    $8, %r10
        decq    %r8
        jnz     .L1_tail_col

.L1_nexti:
        leaq    (%rsi,%r14,8), %rsi        /* next row of A */
        decq    %rcx
        jnz     .L1_i

        /* ================ Pass 2: D = beta*D + tmp * C =============== */
        /* rdi = C base   rsi = &tmp[i][0]    rdx = &C[0][j]
         * r10 = &D[i][j] rax = &tmp[i][k]   r11 = &C[k][j]
         * r8 = columns left, r9 = k counter (nj), rcx = i counter
         */
        movq    80(%rsp), %rdi             /* C */
        movq    %rbx, %rsi                 /* &tmp[i][0] */
        movq    %rbp, %r10                 /* &D[i][j] (contiguous rows) */
        movq    %r12, %rcx                 /* i counter */
        vbroadcastsd 8(%rsp), %ymm15       /* ymm15 = beta */

.L2_i:
        movq    %rdi, %rdx                 /* &C[0][j]  (j = 0) */
        movq    %r15, %r8                  /* columns left = nl */

.L2_j:
        cmpq    $8, %r8
        jb      .L2_j4

        /* ---- 8-column vector block ---- */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r13, %r9
        vmovupd (%r10), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0       /* beta * D[i][j..j+3] */
        vmovupd 32(%r10), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1       /* beta * D[i][j+4..j+7] */
.L2_k8:
        vbroadcastsd (%rax), %ymm2         /* tmp[i][k] */
        vmovupd (%r11), %ymm3              /* C[k][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm3            /* C[k][j+4..j+7] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax                   /* next k: tmp[i][k+1] */
        leaq    (%r11,%r15,8), %r11        /* next row of C */
        decq    %r9
        jnz     .L2_k8
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        addq    $64, %rdx
        addq    $64, %r10
        subq    $8, %r8
        jmp     .L2_j

.L2_j4:
        cmpq    $4, %r8
        jb      .L2_tail

        /* ---- 4-column vector block ---- */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r13, %r9
        vmovupd (%r10), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
.L2_k4:
        vbroadcastsd (%rax), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%r11,%r15,8), %r11
        decq    %r9
        jnz     .L2_k4
        vmovupd %ymm0, (%r10)
        addq    $32, %rdx
        addq    $32, %r10
        subq    $4, %r8

.L2_tail:
        testq   %r8, %r8
        jz      .L2_nexti

        /* ---- scalar column tail (1 .. 3 columns) ---- */
.L2_tail_col:
        vmovsd  (%r10), %xmm0
        vmulsd  8(%rsp), %xmm0, %xmm0      /* beta * D[i][j] */
        movq    %rsi, %rax
        movq    %rdx, %r11
        movq    %r13, %r9
.L2_tail_k:
        vmovsd  (%rax), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2       /* tmp[i][k] * C[k][j] */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rax
        leaq    (%r11,%r15,8), %r11
        decq    %r9
        jnz     .L2_tail_k
        vmovsd  %xmm0, (%r10)
        addq    $8, %rdx
        addq    $8, %r10
        decq    %r8
        jnz     .L2_tail_col

.L2_nexti:
        leaq    (%rsi,%r13,8), %rsi        /* next row of tmp */
        decq    %rcx
        jnz     .L2_i

        /* --------------------------- epilogue ------------------------ */
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
