/*
 * mm2:  tmp = alpha * (A * B)
 *       D   = beta  * D + tmp * C
 *
 *   A   : ni x nk      (row major)
 *   B   : nk x nj      (row major)
 *   C   : nj x nl      (row major)
 *   D   : ni x nl      (row major, input + output)
 *   tmp : ni x nj      (scratch)
 *
 * x86-64 System V, GNU as (AT&T), SSE2/AVX/AVX2 only.
 *
 * Main loops (in the hot triply-nested situation) vectorise over 4
 * consecutive columns of the destination/inner matrix with AVX
 * (vmovupd/vbroadcastsd/vmulpd/vaddpd); the remaining 0..3 columns are
 * handled with scalar SSE2 code.  The k/j reduction loops are unrolled
 * by 4 with a peeled remainder.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---- save callee-saved registers and build a local frame ---- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        /* local frame (offsets from %rsp):
         *   0 : B base        8 : C base       16 : D base
         *  24 : ni            32 : nj          40 : nk      48 : nl
         *  56 : nj*8          64 : nk*8        72 : nl*8
         *  80 : alpha         88 : beta        96 : tmp    104 : A
         *
         * stack arguments (5 pushes + 128 = 176 bytes below entry rsp):
         * 176(%rsp) = B, 184(%rsp) = C, 192(%rsp) = D
         */

        movsd   %xmm0, 80(%rsp)                 /* alpha */
        movsd   %xmm1, 88(%rsp)                 /* beta  */

        movq    %rdi, 24(%rsp)                  /* ni */
        movq    %rsi, 32(%rsp)                  /* nj */
        movq    %rdx, 40(%rsp)                  /* nk */
        movq    %rcx, 48(%rsp)                  /* nl */
        movq    %r8,  96(%rsp)                  /* tmp */
        movq    %r9, 104(%rsp)                  /* A   */

        movq    176(%rsp), %rax                 /* B */
        movq    184(%rsp), %rbx                 /* C */
        movq    192(%rsp), %rbp                 /* D */
        movq    %rax,  0(%rsp)
        movq    %rbx,  8(%rsp)
        movq    %rbp, 16(%rsp)

        leaq    (,%rsi,8), %rax                 /* nj*8 : stride of B rows / tmp rows */
        movq    %rax, 56(%rsp)
        leaq    (,%rdx,8), %rax                 /* nk*8 : stride of A rows */
        movq    %rax, 64(%rsp)
        leaq    (,%rcx,8), %rax                 /* nl*8 : stride of C rows / D rows */
        movq    %rax, 72(%rsp)

        vbroadcastsd 80(%rsp), %ymm12           /* ymm12 = alpha, alpha, alpha, alpha */

/* =====================================================================
 *  Phase 1 :  tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
 * =====================================================================
 *  r13 = &A(i,0)          r14 = &tmp(i,0)
 *  r15 = &B(0,jb) block   r8  = &tmp(i,jb) block
 *  rcx = remaining cols   r10 = nk              r11 = nj*8 (B row stride)
 *  rdi = i counter
 */
        movq    104(%rsp), %r13                 /* &A(0,0)  */
        movq     96(%rsp), %r14                 /* &tmp(0,0) */
        movq     24(%rsp), %rdi                 /* ni */

L_i1:
        movq    %r14, %r8                       /* &tmp(i,0) */
        movq     0(%rsp), %r15                  /* &B(0,0)   */
        movq    32(%rsp), %rcx                  /* nj        */
        movq    56(%rsp), %r11                  /* nj*8      */
        movq    40(%rsp), %r10                  /* nk        */

L_j1:                                           /* blocks of 4 columns of tmp */
        cmpq    $4, %rcx
        jl      L_t1

        vpxor   %ymm15, %ymm15, %ymm15          /* acc = 0 */
        movq    %r13, %rax                      /* A scan  */
        movq    %r15, %rbx                      /* B scan  */
        movq    %r10, %rdx                      /* nk */
        movq    %rdx, %rbp
        andq    $3, %rbp                        /* nk mod 4 */
        je      L_k1_main

L_k1_rem:                                       /* peeled leftover iterations */
        vbroadcastsd     (%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    $8, %rax
        addq    %r11, %rbx
        decq    %rbp
        jg      L_k1_rem

L_k1_main:
        shrq    $2, %rdx                        /* nk / 4 */
        testq   %rdx, %rdx
        je      L_k1_end

L_k1_loop:                                      /* 4 unrolled lanes of the k loop */
        vbroadcastsd     (%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd    8(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd   16(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd   24(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        addq    $32, %rax
        decq    %rdx
        jg      L_k1_loop

L_k1_end:
        vmulpd   %ymm12, %ymm15, %ymm15         /* * alpha */
        vmovupd  %ymm15, (%r8)                  /* tmp(i, jb..jb+3) */
        addq    $32, %r8
        addq    $32, %r15
        subq    $4, %rcx
        jmp     L_j1

L_t1:                                           /* 0..3 remaining columns, scalar */
        testq   %rcx, %rcx
        jle     L_i1_next

        vxorps  %xmm0, %xmm0, %xmm0             /* scalar accumulator */
        movq    %r13, %rax
        movq    %r15, %rbx
        movq    %r10, %rdx
L_k1t:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rbx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r11, %rbx
        decq    %rdx
        jg      L_k1t

        vmulsd  80(%rsp), %xmm0, %xmm0          /* * alpha */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r15
        decq    %rcx
        jmp     L_t1

L_i1_next:
        addq    64(%rsp), %r13                  /* next row of A   */
        addq    56(%rsp), %r14                  /* next row of tmp */
        decq    %rdi
        jg      L_i1

/* =====================================================================
 *  Phase 2 :  D(i,l) = beta * D(i,l) + sum_j tmp(i,j) * C(j,l)
 * =====================================================================
 *  r13 = &tmp(i,0)        r14 = &D(i,0)
 *  r15 = &C(0,lb) block   r8  = &D(i,lb) block
 *  rcx = remaining cols   r10 = nj            r11 = nl*8 (C row stride)
 *  rdi = i counter
 */
        vbroadcastsd 88(%rsp), %ymm13           /* ymm13 = beta, beta, beta, beta */

        movq     96(%rsp), %r13                 /* &tmp(0,0) */
        movq     16(%rsp), %r14                 /* &D(0,0)   */
        movq     24(%rsp), %rdi                 /* ni        */

L_i2:
        movq    %r14, %r8                       /* &D(i,0) */
        movq     8(%rsp), %r15                  /* &C(0,0) */
        movq    48(%rsp), %rcx                  /* nl      */
        movq    72(%rsp), %r11                  /* nl*8    */
        movq    32(%rsp), %r10                  /* nj      */

L_j2:                                           /* blocks of 4 columns of D */
        cmpq    $4, %rcx
        jl      L_t2

        vpxor   %ymm15, %ymm15, %ymm15          /* acc = 0 */
        movq    %r13, %rax                      /* tmp scan */
        movq    %r15, %rbx                      /* C   scan */
        movq    %r10, %rdx                      /* nj */
        movq    %rdx, %rbp
        andq    $3, %rbp                        /* nj mod 4 */
        je      L_k2_main

L_k2_rem:
        vbroadcastsd     (%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    $8, %rax
        addq    %r11, %rbx
        decq    %rbp
        jg      L_k2_rem

L_k2_main:
        shrq    $2, %rdx                        /* nj / 4 */
        testq   %rdx, %rdx
        je      L_k2_end

L_k2_loop:
        vbroadcastsd     (%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd    8(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd   16(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        vbroadcastsd   24(%rax), %ymm14
        vmulpd           (%rbx), %ymm14, %ymm14
        vaddpd           %ymm14, %ymm15, %ymm15
        addq    %r11, %rbx
        addq    $32, %rax
        decq    %rdx
        jg      L_k2_loop

L_k2_end:
        vmulpd  (%r8), %ymm13, %ymm14           /* beta * D(i,lb..lb+3) */
        vaddpd  %ymm14, %ymm15, %ymm15
        vmovupd %ymm15, (%r8)
        addq    $32, %r8
        addq    $32, %r15
        subq    $4, %rcx
        jmp     L_j2

L_t2:                                           /* 0..3 remaining columns, scalar */
        testq   %rcx, %rcx
        jle     L_i2_next

        vxorps  %xmm0, %xmm0, %xmm0
        movq    %r13, %rax
        movq    %r15, %rbx
        movq    %r10, %rdx
L_k2t:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rbx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r11, %rbx
        decq    %rdx
        jg      L_k2t

        vmulsd  (%r8), %xmm13, %xmm1            /* beta * D(i,lb) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r15
        decq    %rcx
        jmp     L_t2

L_i2_next:
        addq    56(%rsp), %r13                  /* next row of tmp */
        addq    72(%rsp), %r14                  /* next row of D   */
        decq    %rdi
        jg      L_i2

/* ---- restore and return ---- */
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
