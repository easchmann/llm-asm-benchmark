/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D)
 *
 *      D = alpha * A * B * C + beta * D
 *
 *  A   : ni x nk        B   : nk x nj        C   : nj x nl
 *  D   : ni x nl        tmp : ni x nj
 *
 *  All matrices are row-major:  element (i,j) of a matrix with c columns
 *  lives at index i*c + j.  D is read and updated from its input values.
 *  tmp is only scratch (it ends up holding alpha*A*B).  No two arrays
 *  overlap.  All dimensions are at least 1.
 *
 *  Algorithm
 *      1)  tmp = alpha * (A * B)          (ni x nk  *  nk x nj)
 *            for i:  tmp[i,:] = 0
 *                    for k:  tmp[i,:] += A[i,k] * B[k,:]
 *                    tmp[i,:] *= alpha
 *      2)  D = beta * D + tmp * C          (ni x nj  *  nj x nl)
 *            for i:  D[i,:] = beta * D[i,:]
 *                    for j:  D[i,:] += tmp[i,j] * C[j,:]
 *
 *  The inner loops process 4/2/1 doubles at a time and the k (resp. j)
 *  loop works on pairs of rows so that the accumulator traffic of the
 *  result row is halved.
 *
 *  System V AMD64 ABI (Linux):
 *      rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *      xmm0 = alpha   xmm1 = beta
 *      r8 = tmp   r9 = A
 *      at entry     :  8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *      after prologue:  16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 *
 *  Register map
 *      %r15 = ni (const)   %rbx = nj (const)   %r13 = nk (const)
 *      %r14 = nl (const)   %r10 = tmp base (const)
 *      %r12 = i counter
 *      %rdi = A / tmp running pointer   %rsi = tmp / D row pointer
 *      %r11 = B / C row (k or j)        %rdx = B / C row (k+1 or j+1)
 *      %rax = element pointer           %rcx = inner element counter
 *      %r9  = k or l counter
 *      %ymm15/%xmm15 = alpha   %ymm7 = beta   %ymm13 = alpha broadcast
 *
 *  Only SSE2 / AVX / AVX2 instructions are used.  No external calls.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        .cfi_startproc
        pushq   %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset %rbp, -16
        movq    %rsp, %rbp
        .cfi_def_cfa_register %rbp
        pushq   %rbx
        .cfi_offset %rbx, -24
        pushq   %r12
        .cfi_offset %r12, -32
        pushq   %r13
        .cfi_offset %r13, -40
        pushq   %r14
        .cfi_offset %r14, -48
        pushq   %r15
        .cfi_offset %r15, -56

        /* ---- park the arguments in callee-saved registers ---- */
        movq    %rdi, %r15              /* ni                    */
        movq    %rsi, %rbx              /* nj                    */
        movq    %rdx, %r13              /* nk                    */
        movq    %rcx, %r14              /* nl                    */
        movq    %r8,  %r10              /* tmp base              */
        movq    %r9,  %rdi              /* A running pointer     */

        vmovaps  %xmm15, %xmm15         /* keep assembler quiet  */
        vmovaps  %xmm0,  %xmm15         /* alpha                 */
        vmovaps  %xmm1,  %xmm14         /* beta                  */
        vmovddup %xmm15, %xmm13         /* [a a]                 */
        vinsertf128 $1, %xmm13, %ymm13, %ymm13   /* [a a a a]   */
        vmovddup %xmm14, %xmm7          /* [b b]                 */
        vinsertf128 $1, %xmm7,  %ymm7,  %ymm7    /* [b b b b]   */

/* =====================================================================
 *  Phase 1 :  tmp = alpha * (A * B)          (ni x nk  *  nk x nj)
 * =====================================================================
 *  for i:
 *     tmp[i,:] = 0
 *     for k in pairs: tmp[i,:] += A[i,k]*B[k,:] + A[i,k+1]*B[k+1,:]
 *     for k left    : tmp[i,:] += A[i,k]*B[k,:]
 *     tmp[i,:] *= alpha
 */
        movq    %r10,     %rsi          /* tmp[i,0] row pointer      */
        movq    %r15,     %r12          /* i counter = ni            */
        vxorpd  %ymm4, %ymm4, %ymm4     /* zero constant             */
        movq    16(%rbp), %r11          /* B row (k) pointer         */

        .p2align 4
.Li1:
        /* ---------- tmp[i,:] = 0 ---------- */
        movq    %rsi, %rax
        movq    %rbx, %rcx              /* nj elements               */
        cmpq    $4, %rcx
        jl      .Lz1_2
        .p2align 4,,10
.Lz1_4:
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lz1_4
.Lz1_2:
        cmpq    $2, %rcx
        jl      .Lz1_1
        vmovupd %xmm4, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
.Lz1_1:
        testq   %rcx, %rcx
        jle     .Lz1_done
        vmovsd  %xmm4, (%rax)
.Lz1_done:

        /* ---------- k loop : two rows of B at a time ---------- */
        movq    %r13, %r9               /* k remaining = nk          */
.Lk_pair:
        cmpq    $2, %r9
        jl      .Lk_last

        vbroadcastsd 0(%rdi), %ymm0     /* a0 = A[i,k]               */
        vbroadcastsd 8(%rdi), %ymm1     /* a1 = A[i,k+1]             */
        leaq    (%r11,%rbx,8), %rdx     /* B[k+1,0]                  */
        movq    %rsi, %rax              /* tmp[i,0]                  */
        movq    %rbx, %rcx              /* nj elements               */
        cmpq    $4, %rcx
        jl      .Lkp_2
        .p2align 4,,10
.Lkp_4:
        vmovupd (%r11), %ymm3
        vmulpd  %ymm0,  %ymm3, %ymm3
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm3
        vmovupd (%rax), %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lkp_4
.Lkp_2:
        cmpq    $2, %rcx
        jl      .Lkp_1
        vmovupd (%r11), %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm1,  %xmm2, %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %r11
        addq    $16, %rdx
        subq    $2, %rcx
.Lkp_1:
        testq   %rcx, %rcx
        jle     .Lkp_done
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm1,  %xmm2, %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
        addq    $8,  %rax
        addq    $8,  %r11
        addq    $8,  %rdx
.Lkp_done:
        /* r11 -> B[k+1,0] , rdx -> B[k+2,0] */
        movq    %rdx, %r11              /* next pair: B row k+2      */
        addq    $16, %rdi               /* two A elements consumed   */
        subq    $2,  %r9
        jmp     .Lk_pair

        /* ---------- lone k (nk odd) ---------- */
.Lk_last:
        testq   %r9, %r9
        jle     .Lk_done                /* nk even: already finished */
        vbroadcastsd (%rdi), %ymm0      /* a = A[i,k]                */
        movq    %rsi, %rax
        movq    %rbx, %rcx
        cmpq    $4, %rcx
        jl      .Lks_2
        .p2align 4,,10
.Lks_4:
        vmovupd (%r11), %ymm3
        vmulpd  %ymm0,  %ymm3, %ymm3
        vmovupd (%rax), %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lks_4
.Lks_2:
        cmpq    $2, %rcx
        jl      .Lks_1
        vmovupd (%r11), %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %r11
        subq    $2, %rcx
.Lks_1:
        testq   %rcx, %rcx
        jle     .Lks_done
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
.Lks_done:
        addq    $8, %rdi                /* one A element consumed    */
.Lk_done:

        /* ---------- tmp[i,:] *= alpha ---------- */
        movq    %rsi, %rax
        movq    %rbx, %rcx
        cmpq    $4, %rcx
        jl      .Lt_2
        .p2align 4,,10
.Lt_4:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm13, %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lt_4
.Lt_2:
        cmpq    $2, %rcx
        jl      .Lt_1
        vmovupd (%rax), %xmm2
        vmulpd  %xmm13, %xmm2, %xmm2
        vmovupd %xmm2, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
.Lt_1:
        testq   %rcx, %rcx
        jle     .Lt_done
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2      /* alpha scalar            */
        vmovsd  %xmm2, (%rax)
.Lt_done:

        /* ---------- next i ---------- */
        movq    16(%rbp), %r11          /* B row 0 for the next i    */
        leaq    (%rsi,%rbx,8), %rsi     /* next tmp row              */
        subq    $1, %r12
        jg      .Li1

/* =====================================================================
 *  Phase 2 :  D = beta * D + tmp * C
 * =====================================================================
 *  for i:
 *     D[i,:]  = beta * D[i,:]
 *     for j in pairs:  D[i,:] += tmp[i,j]*C[j,:] + tmp[i,j+1]*C[j+1,:]
 *     for j left  :  D[i,:] += tmp[i,j]*C[j,:]
 */
        movq    %r15,     %r12          /* i counter = ni            */
        movq    %r10,     %rdi          /* tmp[i,0] row pointer      */
        movq    32(%rbp), %rsi          /* D[i,0] row pointer        */

        .p2align 4
.Li2:
        movq    24(%rbp), %r11          /* C row (j) pointer = base  */

        /* ---------- D[i,:] *= beta ---------- */
        movq    %rsi, %rax
        movq    %r14, %r9               /* nl elements               */
        cmpq    $4, %r9
        jl      .Lb_2
        .p2align 4,,10
.Lb_4:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm7,  %ymm2, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        subq    $4, %r9
        cmpq    $4, %r9
        jge     .Lb_4
.Lb_2:
        cmpq    $2, %r9
        jl      .Lb_1
        vmovupd (%rax), %xmm2
        vmulpd  %xmm7,  %xmm2, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        subq    $2, %r9
.Lb_1:
        testq   %r9, %r9
        jle     .Lb_done
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm7,  %xmm2, %xmm2
        vmovsd  %xmm2,  (%rax)
.Lb_done:

        /* ---------- j loop : two rows of C at a time ---------- */
        movq    %rbx, %rcx              /* j remaining = nj          */
.Lj_pair:
        cmpq    $2, %rcx
        jl      .Lj_last

        vbroadcastsd 0(%rdi), %ymm0     /* t0 = tmp[i,j]             */
        vbroadcastsd 8(%rdi), %ymm1     /* t1 = tmp[i,j+1]           */
        leaq    (%r11,%r14,8), %rdx     /* C[j+1,0]                  */
        movq    %rsi, %rax              /* D[i,0]                    */
        movq    %r14, %r9               /* nl elements               */
        cmpq    $4, %r9
        jl      .Ljc_2
        .p2align 4,,10
.Ljc_4:
        vmovupd (%r11), %ymm3
        vmulpd  %ymm0,  %ymm3, %ymm3
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm3
        vmovupd (%rax), %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %r9
        cmpq    $4, %r9
        jge     .Ljc_4
.Ljc_2:
        cmpq    $2, %r9
        jl      .Ljc_1
        vmovupd (%r11), %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm1,  %xmm2, %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %r11
        addq    $16, %rdx
        subq    $2, %r9
.Ljc_1:
        testq   %r9, %r9
        jle     .Ljc_done
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm1,  %xmm2, %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
        addq    $8,  %rax
        addq    $8,  %r11
        addq    $8,  %rdx
.Ljc_done:
        /* r11 -> C[j+1,0] , rdx -> C[j+2,0] */
        movq    %rdx, %r11              /* next pair: C row j+2      */
        addq    $16, %rdi               /* two tmp elements consumed */
        subq    $2,  %rcx
        jmp     .Lj_pair

        /* ---------- lone j (nj odd) ---------- */
.Lj_last:
        testq   %rcx, %rcx
        jle     .Lj_done                /* nj even: already finished */
        vbroadcastsd (%rdi), %ymm0      /* t = tmp[i,j]              */
        movq    %rsi, %rax
        movq    %r14, %r9
        cmpq    $4, %r9
        jl      .Ljs_2
        .p2align 4,,10
.Ljs_4:
        vmovupd (%r11), %ymm3
        vmulpd  %ymm0,  %ymm3, %ymm3
        vmovupd (%rax), %ymm2
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %r9
        cmpq    $4, %r9
        jge     .Ljs_4
.Ljs_2:
        cmpq    $2, %r9
        jl      .Ljs_1
        vmovupd (%r11), %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %r11
        subq    $2, %r9
.Ljs_1:
        testq   %r9, %r9
        jle     .Ljs_done
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
.Ljs_done:
        addq    $8, %rdi                /* one tmp element consumed  */
.Lj_done:

        /* ---------- next i ----------
         *   rdi already points to the next tmp row (it advanced by
         *   exactly nj elements), rsi must advance by nl elements.
         */
        leaq    (%rsi,%r14,8), %rsi     /* next D row                */
        subq    $1, %r12
        jg      .Li2

        /* ---------- return ---------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .cfi_endproc
        .size   mm2, .-mm2

        .section        .note.GNU-stack,"",@progbits
