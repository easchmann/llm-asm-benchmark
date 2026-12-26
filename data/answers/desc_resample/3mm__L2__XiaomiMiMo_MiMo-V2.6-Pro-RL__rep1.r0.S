/*
 * mm3 - computes G = (A*B)(C*D)
 *
 *   A : ni x nk   B : nk x nj   E : ni x nj   (scratch result of A*B)
 *   C : nj x nm   D : nm x nl   F : nj x nl   (scratch result of C*D)
 *   result        G : ni x nl
 *
 * All matrices are stored row-major.  E and F are used as scratch for the
 * two intermediate products and their final contents are irrelevant.
 *
 * The function is a leaf function: it never calls anything.
 * Only SSE2 / AVX / AVX2 (and AVX-1) instructions are used.
 *
 * System V ABI: ni=r8?  (see the register map just below)
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm,
 *   r9 = E, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F,
 *   [rsp+32]=C, [rsp+40]=D, [rsp+48]=G   (on entry)
 */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $48, %rsp               /* 6 local slots */

        /* Fill the local slots (rsp-relative)                            */
        movq    %rdi,  0(%rsp)          /* ni                             */
        movq    %rsi,  8(%rsp)          /* nj                             */
        movq    %rdx, 16(%rsp)          /* nk                             */
        movq    %rcx, 24(%rsp)          /* nl                             */
        movq    %r8,  32(%rsp)          /* nm                             */
        movq    %r9,  40(%rsp)          /* E                              */

        /*
         * Locals layout (constant for the whole function):
         *   rsp+  0 : ni       rsp+104 : A      rsp+120 : F
         *   rsp+  8 : nj       rsp+112 : B      rsp+128 : C
         *   rsp+ 16 : nk                       rsp+136 : D
         *   rsp+ 24 : nl                       rsp+144 : G
         *   rsp+ 32 : nm
         *   rsp+ 40 : E
         */

        /* ---------------- E = A * B ---------------- */
        movq     0(%rsp), %r8           /* nr = ni                        */
        movq     8(%rsp), %r9           /* nc = nj                        */
        movq    16(%rsp), %r10          /* K  = nk                        */
        movq   104(%rsp), %rdi          /* P = A                          */
        movq   112(%rsp), %rsi          /* Q = B                          */
        movq    40(%rsp), %rdx          /* R = E                          */
        lea     mm3_stage2(%rip), %r15
        jmp     mm3_kernel

mm3_stage2:
        /* ---------------- F = C * D ---------------- */
        movq     8(%rsp), %r8           /* nr = nj                        */
        movq    24(%rsp), %r9           /* nc = nl                        */
        movq    32(%rsp), %r10          /* K  = nm                        */
        movq   128(%rsp), %rdi          /* P = C                          */
        movq   136(%rsp), %rsi          /* Q = D                          */
        movq   120(%rsp), %rdx          /* R = F                          */
        lea     mm3_stage3(%rip), %r15
        jmp     mm3_kernel

mm3_stage3:
        /* ---------------- G = E * F ---------------- */
        movq     0(%rsp), %r8           /* nr = ni                        */
        movq    24(%rsp), %r9           /* nc = nl                        */
        movq     8(%rsp), %r10          /* K  = nj                        */
        movq    40(%rsp), %rdi          /* P = E                          */
        movq   120(%rsp), %rsi          /* Q = F                          */
        movq   144(%rsp), %rdx          /* R = G                          */
        lea     mm3_exit(%rip), %r15
        jmp     mm3_kernel

mm3_exit:
        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .p2align 4
/*
 * Generic kernel:  R(nr x nc) += P(nr x K) * Q(K x nc),  with R initialised
 * to zero first.  The accumulation over the K dimension is performed in
 * increasing k order, so every output element receives exactly the same
 * sequence of rounding steps as a straightforward triple loop.
 *
 * Input registers:
 *   %r8  = nr   %r9 = nc   %r10 = K
 *   %rdi = P    %rsi = Q   %rdx = R
 *   %r15 = continuation label (tail-jumped on completion; not a call)
 *
 * Scratch: rax, rbx, rcx, r11, r12, ymm0-2
 */
mm3_kernel:
        /* ---------- zero R (nr*nc doubles) ---------- */
        movq    %r8, %rax
        imulq   %r9, %rax               /* rax = number of elements       */
        xorl    %ecx, %ecx
        vpxor   %ymm0, %ymm0, %ymm0
mm3_zero_vec:
        leaq    4(%rcx), %r11
        cmpq    %rax, %r11
        ja      mm3_zero_tail
        vmovups %ymm0, (%rdx,%rcx,8)
        movq    %r11, %rcx
        jmp     mm3_zero_vec
mm3_zero_tail:
        cmpq    %rax, %rcx
        jae     mm3_zero_done
        movq    $0, (%rdx,%rcx,8)
        incq    %rcx
        jmp     mm3_zero_tail
mm3_zero_done:

        movq    %r9, %r12
        andq    $-4, %r12               /* number of columns processed at
                                           full 4-wide vector width        */
        xorq    %rax, %rax              /* i = 0                          */
mm3_i_loop:
        cmpq    %r8, %rax
        jae     mm3_kernel_done
        movq    %rsi, %rbx              /* Qk = first row of Q            */
        xorq    %rcx, %rcx              /* k = 0                          */
mm3_k_loop:
        cmpq    %r10, %rcx
        jae     mm3_next_i

        vbroadcastsd (%rdi), %ymm0      /* ymm0 = P[i][k]                 */
        addq    $8, %rdi                /* advance P row pointer          */

        xorq    %r11, %r11              /* j = 0                          */
mm3_j_vec:
        cmpq    %r12, %r11
        jae     mm3_j_sca
        vmovupd (%rbx,%r11,8), %ymm1    /* Q[k][j..j+3]                   */
        vmovupd (%rdx,%r11,8), %ymm2    /* R[i][j..j+3]                   */
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovups %ymm2, (%rdx,%r11,8)
        addq    $4, %r11
        jmp     mm3_j_vec
mm3_j_sca:
        cmpq    %r9, %r11
        jae     mm3_next_k
        vmovsd  (%rbx,%r11,8), %xmm1
        vmovsd  (%rdx,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%r11,8)
        incq    %r11
        jmp     mm3_j_sca

mm3_next_k:
        leaq    (%rbx,%r9,8), %rbx      /* Qk += nc (next row of Q)       */
        incq    %rcx
        jmp     mm3_k_loop

mm3_next_i:
        leaq    (%rdx,%r9,8), %rdx      /* R row pointer += nc            */
        incq    %rax
        jmp     mm3_i_loop

mm3_kernel_done:
        jmp     *%r15                   /* continue with the next stage   */

        .size   mm3, .-mm3
