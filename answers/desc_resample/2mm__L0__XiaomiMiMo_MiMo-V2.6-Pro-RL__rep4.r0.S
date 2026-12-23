        .text
        .globl  mm2
        .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV ABI:  rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 *            r8=tmp r9=A    stack: B=8/24... (see below)
 *
 * callee saved regs used: rbx=ni, r12=nj, r13=nk, r14=nl, r15=tmp
 * after the 5 pushes:  B=48(%rsp)  C=56(%rsp)  D=64(%rsp)
 *
 * ymm14 = alpha broadcast,  ymm15 = beta broadcast
 * Both phases vectorise over the column index (blocks of 8, then 4,
 * then a scalar tail).  The accumulate order per element is identical
 * to the reference C code, so the results are bit identical.
 */
mm2:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* ni */
        movq    %rsi, %r12              /* nj */
        movq    %rdx, %r13              /* nk */
        movq    %rcx, %r14              /* nl */
        movq    %r8,  %r15              /* tmp */
        /* r9 = A */

        vbroadcastsd %xmm0, %ymm14      /* alpha */
        vbroadcastsd %xmm1, %ymm15      /* beta  */

/* =====================================================================
 *  Phase 1 :  tmp[i,j] = sum_k alpha * A[i,k] * B[k,j]
 * =====================================================================
 *  rdi  = A row pointer   r11 = tmp row pointer
 *  r10  = B base          r8  = i counter
 *  rcx  = column offset   rax = limit / remaining
 *  rdx  = k counter       rsi = A k-cursor   r9 = B k-cursor
 */
        movq    48(%rsp), %r10          /* B */
        movq    %r9,  %rdi              /* &A[0,0] */
        movq    %r15, %r11              /* &tmp[0,0] */
        movq    %rbx, %r8               /* i counter */
        testq   %r8, %r8
        jz      .L_p2

.L_p1_i:
        movq    %r12, %rax
        andq    $-8, %rax               /* nj & ~7 : limit for 8-wide blocks */
        xorl    %ecx, %ecx              /* j = 0 */

.L_p1_b8:
        cmpq    %rax, %rcx
        jge     .L_p1_rem

        vxorpd  %ymm0, %ymm0, %ymm0     /* acc lanes 0..3 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc lanes 4..7 */

        movq    %r13, %rdx              /* k count = nk */
        testq   %rdx, %rdx
        je      .L_p1_k8e
        movq    %rdi, %rsi              /* &A[i,0] */
        movq    %r10, %r9               /* &B[0,0] */
.L_p1_k8:
        vbroadcastsd (%rsi), %ymm2      /* A[i,k] */
        vmulpd  %ymm2, %ymm14, %ymm2    /* alpha * A[i,k]          */
        vmovupd (%r9,%rcx,8), %ymm3     /* B[k, j..j+3]            */
        vmulpd  %ymm3, %ymm2, %ymm3     /* (alpha*A) * B           */
        vaddpd  %ymm3, %ymm0, %ymm0     /* acc += term             */
        vmovupd 32(%r9,%rcx,8), %ymm3   /* B[k, j+4..j+7]          */
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rsi                /* next k in the A row     */
        leaq    (%r9,%r12,8), %r9       /* next B row              */
        decq    %rdx
        jnz     .L_p1_k8
.L_p1_k8e:
        leaq    (%r11,%rcx,8), %rsi
        vmovupd %ymm0, (%rsi)           /* tmp[i, j..j+3] */
        vmovupd %ymm1, 32(%rsi)         /* tmp[i, j+4..j+7] */
        addq    $8, %rcx
        jmp     .L_p1_b8

.L_p1_rem:
        movq    %r12, %rax
        subq    %rcx, %rax              /* remaining columns */
        jz      .L_p1_next
        cmpq    $4, %rax
        jb      .L_p1_scalar            /* 1..3 columns left */

        /* ---- 4-wide tail block ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rdx
        testq   %rdx, %rdx
        je      .L_p1_k4e
        movq    %rdi, %rsi
        movq    %r10, %r9
.L_p1_k4:
        vbroadcastsd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm14, %ymm2
        vmovupd (%r9,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rsi
        leaq    (%r9,%r12,8), %r9
        decq    %rdx
        jnz     .L_p1_k4
.L_p1_k4e:
        vmovupd %ymm0, (%r11,%rcx,8)
        addq    $4, %rcx
        subq    $4, %rax
        jz      .L_p1_next

        /* ---- 1..3 scalar columns ---- */
.L_p1_scalar:
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0 */
        movq    %r13, %rdx
        testq   %rdx, %rdx
        je      .L_p1_ske
        movq    %rdi, %rsi
        movq    %r10, %r9
.L_p1_sk:
        vmovsd  (%rsi), %xmm2           /* A[i,k] */
        vmulsd  %xmm2, %xmm14, %xmm2    /* alpha * A[i,k] */
        vmovsd  (%r9,%rcx,8), %xmm3     /* B[k,j] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        leaq    (%r9,%r12,8), %r9
        decq    %rdx
        jnz     .L_p1_sk
.L_p1_ske:
        vmovsd  %xmm0, (%r11,%rcx,8)
        incq    %rcx
        decq    %rax
        jnz     .L_p1_scalar

.L_p1_next:
        leaq    (%rdi,%r13,8), %rdi     /* A row += nk */
        leaq    (%r11,%r12,8), %r11     /* tmp row += nj */
        decq    %r8
        jnz     .L_p1_i

/* =====================================================================
 *  Phase 2 :  D[i,j] = beta * D[i,j] + sum_k tmp[i,k] * C[k,j]
 * =====================================================================
 *  rdi  = D row pointer   r11 = tmp row pointer
 *  r10  = C base          r8  = i counter
 *  rcx  = column offset   rax = limit / remaining
 *  rdx  = k counter       rsi = tmp k-cursor   r9 = C k-cursor
 */
.L_p2:
        movq    56(%rsp), %r10          /* C */
        movq    64(%rsp), %rdi          /* &D[0,0] */
        movq    %r15, %r11              /* &tmp[0,0] */
        movq    %rbx, %r8               /* i counter */
        testq   %r8, %r8
        jz      .L_done

.L_p2_i:
        movq    %r14, %rax
        andq    $-8, %rax               /* nl & ~7 */
        xorl    %ecx, %ecx              /* j = 0 */

.L_p2_b8:
        cmpq    %rax, %rcx
        jge     .L_p2_rem

        vmovupd (%rdi,%rcx,8), %ymm0    /* D[i, j..j+3]   */
        vmulpd  %ymm0, %ymm15, %ymm0    /* * beta         */
        vmovupd 32(%rdi,%rcx,8), %ymm1  /* D[i, j+4..j+7] */
        vmulpd  %ymm1, %ymm15, %ymm1

        movq    %r12, %rdx              /* k count = nj */
        testq   %rdx, %rdx
        je      .L_p2_k8e
        movq    %r11, %rsi              /* &tmp[i,0] */
        movq    %r10, %r9               /* &C[0,0]   */
.L_p2_k8:
        vbroadcastsd (%rsi), %ymm2      /* tmp[i,k] */
        vmovupd (%r9,%rcx,8), %ymm3     /* C[k, j..j+3] */
        vmulpd  %ymm3, %ymm2, %ymm3     /* tmp * C      */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r9,%rcx,8), %ymm3   /* C[k, j+4..j+7] */
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rsi
        leaq    (%r9,%r14,8), %r9       /* next C row */
        decq    %rdx
        jnz     .L_p2_k8
.L_p2_k8e:
        vmovupd %ymm0, (%rdi,%rcx,8)
        vmovupd %ymm1, 32(%rdi,%rcx,8)
        addq    $8, %rcx
        jmp     .L_p2_b8

.L_p2_rem:
        movq    %r14, %rax
        subq    %rcx, %rax              /* remaining columns */
        jz      .L_p2_next
        cmpq    $4, %rax
        jb      .L_p2_scalar

        /* ---- 4-wide tail block ---- */
        vmovupd (%rdi,%rcx,8), %ymm0
        vmulpd  %ymm0, %ymm15, %ymm0
        movq    %r12, %rdx
        testq   %rdx, %rdx
        je      .L_p2_k4e
        movq    %r11, %rsi
        movq    %r10, %r9
.L_p2_k4:
        vbroadcastsd (%rsi), %ymm2
        vmovupd (%r9,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rsi
        leaq    (%r9,%r14,8), %r9
        decq    %rdx
        jnz     .L_p2_k4
.L_p2_k4e:
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        subq    $4, %rax
        jz      .L_p2_next

        /* ---- 1..3 scalar columns ---- */
.L_p2_scalar:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vmulsd  %xmm0, %xmm15, %xmm0    /* D *= beta */
        movq    %r12, %rdx
        testq   %rdx, %rdx
        je      .L_p2_ske
        movq    %r11, %rsi
        movq    %r10, %r9
.L_p2_sk:
        vmovsd  (%rsi), %xmm2           /* tmp[i,k] */
        vmovsd  (%r9,%rcx,8), %xmm3     /* C[k,j]   */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        leaq    (%r9,%r14,8), %r9
        decq    %rdx
        jnz     .L_p2_sk
.L_p2_ske:
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        decq    %rax
        jnz     .L_p2_scalar

.L_p2_next:
        leaq    (%rdi,%r14,8), %rdi     /* D row += nl   */
        leaq    (%r11,%r12,8), %r11     /* tmp row += nj */
        decq    %r8
        jnz     .L_p2_i

.L_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
