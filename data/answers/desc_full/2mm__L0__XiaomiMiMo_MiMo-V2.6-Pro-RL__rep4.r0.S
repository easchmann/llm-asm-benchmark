/*
 * mm2:
 *   tmp = alpha * A * B;   D = beta * D + tmp * C
 *
 * A : ni x nk, B : nk x nj, C : nj x nl, D : ni x nl, tmp : ni x nj
 * All matrices are row-major.  D is read and written; tmp is scratch.
 *
 * System V AMD64 ABI arguments:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   8(sp) = B, 16(sp) = C, 24(sp) = D     (at entry)
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---- saved registers (48 bytes) -> stack args at 56/64/72 ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = ni                */
        movq    %rsi, %r14              /* r14 = nj                */
        movq    %rdx, %r13              /* r13 = nk                */
        movq    %rcx, %r12              /* r12 = nl                */
        movq    %r8,  %rbx              /* rbx = tmp base          */
        movq    56(%rsp), %r10          /* r10 = B base            */
        movsd   %xmm0, %xmm15           /* alpha (scalar, kept)    */
        movsd   %xmm1, %xmm14           /* beta  (scalar, kept)    */
        /*          %r9          = running A pointer (8 per k, auto advances rows) */

/* =======================================================================
 * Phase 1 :  tmp[i,nj] = sum_k (alpha * A[i,k]) * B[k,nj]
 * ======================================================================= */
        movq    %r15, %rax              /* i counter */
        movq    %rbx, %rbp              /* running tmp-row pointer */
.L0:                                    /* ---- i loop ---- */
        /* zero tmp row (nj doubles at (%rbp)) : 0.0, like the reference */
        movq    %rbp, %rdi
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %r14, %rcx
        shrq    $2, %rcx                /* nj / 4 */
        testq   %rcx, %rcx
        je      .L2
.L1:
        vmovupd %ymm7, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jne     .L1
.L2:
        movq    %r14, %rdx
        andq    $3, %rdx                /* nj % 4 */
        je      .L4
.L3:
        movq    $0, (%rdi)              /* store +0.0 */
        addq    $8, %rdi
        decq    %rdx
        jne     .L3
.L4:
        movq    %r10, %r11              /* B row pointer = B base */
        movq    %r13, %r8               /* k counter = nk */
.L5:                                    /* ---- k loop ---- */
        vmovsd  (%r9), %xmm12           /* A[i,k] */
        vmulsd  %xmm15, %xmm12, %xmm12  /* alpha * A[i,k]   (same rounding as C) */
        vbroadcastsd %xmm12, %ymm9      /* broadcast the factor */

        movq    %rbp, %rdi              /* tmp row */
        movq    %r11, %rsi              /* B row   */
        movq    %r14, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        je      .L7
.L6:                                    /* j : 4 doubles per iteration */
        vmovupd (%rdi), %ymm10          /* tmp   */
        vmulpd  (%rsi), %ymm9, %ymm11   /* a * B */
        vaddpd  %ymm11, %ymm10, %ymm10  /* tmp + a*B */
        vmovupd %ymm10, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rcx
        jne     .L6
.L7:
        movq    %r14, %rdx
        andq    $3, %rdx
        je      .L9
.L8:                                    /* scalar tail */
        vmovsd  (%rdi), %xmm10
        vmulsd  (%rsi), %xmm9, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  %xmm10, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rdx
        jne     .L8
.L9:
        addq    $8, %r9                 /* next A element             */
        leaq    (%r11, %r14, 8), %r11   /* next B row (8*nj bytes)    */
        decq    %r8
        jne     .L5

        leaq    (%rbp, %r14, 8), %rbp   /* next tmp row (8*nj bytes)  */
        decq    %rax
        jne     .L0

/* =======================================================================
 * Phase 2 :  D[i,l] = beta*D[i,l] + sum_k tmp[i,k] * C[k,l]
 * ======================================================================= */
        movq    64(%rsp), %r10          /* r10 = C base              */
        movq    72(%rsp), %rbp          /* rbp = running D-row ptr   */
        vbroadcastsd %xmm14, %ymm6      /* beta broadcast            */
        movq    %r12, %rax
        shrq    $2, %rax                /* rax = nl / 4              */
        movq    %r12, %r9
        andq    $3, %r9                 /* r9  = nl % 4              */
        /*          %r15 = i counter, %rbx = running tmp pointer       */

.L10:                                   /* ---- i loop ---- */
        /* D row *= beta */
        movq    %rbp, %rdi
        movq    %rax, %rcx
        testq   %rcx, %rcx
        je      .L12
.L11:
        vmovupd (%rdi), %ymm10
        vmulpd  %ymm6, %ymm10, %ymm10
        vmovupd %ymm10, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jne     .L11
.L12:
        movq    %r9, %rdx
        testq   %rdx, %rdx
        je      .L14
.L13:
        vmovsd  (%rdi), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vmovsd  %xmm10, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jne     .L13
.L14:
        movq    %r10, %r11              /* C row pointer = C base */
        movq    %r14, %r8               /* k counter = nj         */
.L15:                                   /* ---- k loop ---- */
        vmovsd   (%rbx), %xmm13         /* tmp[i,k] */
        vbroadcastsd %xmm13, %ymm13

        movq     %rbp, %rdi             /* D row    */
        movq     %r11, %rsi             /* C row    */
        movq     %rax, %rcx
        testq    %rcx, %rcx
        je       .L17
.L16:                                   /* l : 4 doubles per iteration */
        vmovupd (%rdi), %ymm10
        vmulpd  (%rsi), %ymm13, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        vmovupd %ymm10, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rcx
        jne     .L16
.L17:
        movq    %r9, %rdx
        testq   %rdx, %rdx
        je      .L19
.L18:                                   /* scalar tail */
        vmovsd  (%rdi), %xmm10
        vmulsd  (%rsi), %xmm13, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  %xmm10, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rdx
        jne     .L18
.L19:
        addq    $8, %rbx                 /* next tmp element */
        leaq    (%r11, %r12, 8), %r11    /* next C row       */
        decq    %r8
        jne     .L15

        leaq    (%rbp, %r12, 8), %rbp    /* next D row       */
        decq    %r15
        jne     .L10

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
