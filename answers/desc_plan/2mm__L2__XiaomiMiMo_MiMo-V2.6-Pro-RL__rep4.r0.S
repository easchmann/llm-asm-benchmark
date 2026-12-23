/* ---------------------------------------------------------------------------
   void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   Row-major layout:
     A : ni x nk      B : nk x nj      C : nj x nl
     tmp : ni x nj    D : ni x nl

   Computes   D = alpha * A * B * C + beta * D
   using      tmp = alpha * A * B        (stage 1)
              D   = tmp * C + beta * D   (stage 2)

   x86-64 System V AMD64 ABI, GNU as, AT&T syntax.  AVX/AVX2 only.

   Vectorisation: 256-bit doubles = 4 doubles.  Each iteration of a column
   block loop works on 32 columns (8 ymm accumulators x 4 lanes), and each
   output element is reduced over k (resp. j) strictly left-to-right, so the
   result is identical to the plain scalar evaluation order.
--------------------------------------------------------------------------- */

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

        /* after 6 pushes: B = 56(%rsp), C = 64(%rsp), D = 72(%rsp) */

        movq    %rsi, %r12              /* r12 = nj*8 : stride of B/tmp rows */
        shlq    $3, %r12
        movq    %rdx, %r13              /* r13 = nk*8 : stride of A rows     */
        shlq    $3, %r13
        movq    %rdi, %r14
        imulq   %r12, %r14
        addq    %r8, %r14               /* r14 = tmp + ni*nj*8 (end of tmp)  */

        movq    56(%rsp), %r10          /* r10 = B                           */
        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha                     */
        movq    %r8, %rbp               /* rbp = tmp row cursor              */
        /* r9 = A row cursor (starts as the argument, advances with r13) */

        /* =================================================================
           Stage 1 :  tmp = alpha * (A * B)
           ================================================================= */

.L1i:   cmpq    %r14, %rbp
        jae     .L1done
        xorq    %r15, %r15              /* byte offset of column block */

        /* ---- 32-column (256 byte) blocks, 8 accumulators ---- */
.L1b32: leaq    256(%r15), %rax
        cmpq    %r12, %rax
        ja      .L1b4
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        movq    %r9, %r11               /* A cursor */
        leaq    (%r9,%r13), %rbx        /* end of A row */
        leaq    (%r10,%r15), %rax       /* B cursor base */

.L1k32: cmpq    %rbx, %r11
        jae     .L1k32d
        vbroadcastsd (%r11), %ymm14
        vmovupd 0(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd 32(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd 64(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd 96(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vmovupd 128(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmovupd 160(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        vmovupd 192(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm8, %ymm8
        vmovupd 224(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9
        addq    $8, %r11
        addq    %r12, %rax
        jmp     .L1k32

.L1k32d:
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7
        vmulpd  %ymm15, %ymm8, %ymm8
        vmulpd  %ymm15, %ymm9, %ymm9
        vmovupd %ymm2, 0(%rbp,%r15)
        vmovupd %ymm3, 32(%rbp,%r15)
        vmovupd %ymm4, 64(%rbp,%r15)
        vmovupd %ymm5, 96(%rbp,%r15)
        vmovupd %ymm6, 128(%rbp,%r15)
        vmovupd %ymm7, 160(%rbp,%r15)
        vmovupd %ymm8, 192(%rbp,%r15)
        vmovupd %ymm9, 224(%rbp,%r15)
        addq    $256, %r15
        jmp     .L1b32

        /* ---- single 4-column (32 byte) blocks ---- */
.L1b4:  leaq    32(%r15), %rax
        cmpq    %r12, %rax
        ja      .L1sc
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    %r9, %r11
        leaq    (%r9,%r13), %rbx
        leaq    (%r10,%r15), %rax

.L1k4:  cmpq    %rbx, %r11
        jae     .L1k4d
        vbroadcastsd (%r11), %ymm14
        vmovupd (%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        addq    $8, %r11
        addq    %r12, %rax
        jmp     .L1k4

.L1k4d: vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, (%rbp,%r15)
        addq    $32, %r15
        jmp     .L1b4

        /* ---- scalar tail: the last (nj & 3) columns ---- */
.L1sc:  cmpq    %r12, %r15
        jae     .L1next
        xorpd   %xmm2, %xmm2
        movq    %r9, %r11
        leaq    (%r9,%r13), %rbx
        leaq    (%r10,%r15), %rax

.L1ks:  cmpq    %rbx, %r11
        jae     .L1ksd
        movsd   (%r11), %xmm3
        mulsd   (%rax), %xmm3
        addsd   %xmm3, %xmm2
        addq    $8, %r11
        addq    %r12, %rax
        jmp     .L1ks

.L1ksd: mulsd   %xmm0, %xmm2
        movsd   %xmm2, (%rbp,%r15)
        addq    $8, %r15
        jmp     .L1sc

.L1next:
        addq    %r12, %rbp              /* next tmp row */
        addq    %r13, %r9               /* next A row   */
        jmp     .L1i

.L1done:
        /* =================================================================
           Stage 2 :  D = tmp * C + beta * D
           ================================================================= */

        movq    64(%rsp), %r11          /* r11 = C */
        movq    72(%rsp), %rbx          /* rbx = D */
        movq    %rcx, %r12
        shlq    $3, %r12                /* r12 = nl*8 : stride of C/D rows  */
        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = nj*8 : stride of tmp rows  */
        vbroadcastsd %xmm1, %ymm15      /* ymm15 = beta                     */
        movq    %r8, %rbp               /* tmp row cursor                   */
        movq    %rbx, %rdx              /* D row cursor                     */

.L2i:   cmpq    %r14, %rbp
        jae     .L2done
        xorq    %r15, %r15

        /* ---- 32-column (256 byte) blocks ---- */
.L2b32: leaq    256(%r15), %rax
        cmpq    %r12, %rax
        ja      .L2b4
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        movq    %rbp, %r9               /* tmp cursor */
        leaq    (%rbp,%r13), %r10       /* end of tmp row */
        leaq    (%r11,%r15), %rax       /* C cursor base */

.L2j32: cmpq    %r10, %r9
        jae     .L2j32d
        vbroadcastsd (%r9), %ymm14
        vmovupd 0(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd 32(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd 64(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd 96(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vmovupd 128(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmovupd 160(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        vmovupd 192(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm8, %ymm8
        vmovupd 224(%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9
        addq    $8, %r9
        addq    %r12, %rax
        jmp     .L2j32

.L2j32d:
        /* each group of 4 columns: D = beta*D + acc */
        vmovupd 0(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd %ymm2, 0(%rdx,%r15)
        vmovupd 32(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rdx,%r15)
        vmovupd 64(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmovupd %ymm4, 64(%rdx,%r15)
        vmovupd 96(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5
        vmovupd %ymm5, 96(%rdx,%r15)
        vmovupd 128(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmovupd %ymm6, 128(%rdx,%r15)
        vmovupd 160(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm7, %ymm7
        vmovupd %ymm7, 160(%rdx,%r15)
        vmovupd 192(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vmovupd %ymm8, 192(%rdx,%r15)
        vmovupd 224(%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vmovupd %ymm9, 224(%rdx,%r15)
        addq    $256, %r15
        jmp     .L2b32

        /* ---- single 4-column (32 byte) blocks ---- */
.L2b4:  leaq    32(%r15), %rax
        cmpq    %r12, %rax
        ja      .L2sc
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    %rbp, %r9
        leaq    (%rbp,%r13), %r10
        leaq    (%r11,%r15), %rax

.L2j4:  cmpq    %r10, %r9
        jae     .L2j4d
        vbroadcastsd (%r9), %ymm14
        vmovupd (%rax), %ymm10
        vmulpd  %ymm10, %ymm14, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        addq    $8, %r9
        addq    %r12, %rax
        jmp     .L2j4

.L2j4d: vmovupd (%rdx,%r15), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%r15)
        addq    $32, %r15
        jmp     .L2b4

        /* ---- scalar tail: the last (nl & 3) columns ---- */
.L2sc:  cmpq    %r12, %r15
        jae     .L2next
        xorpd   %xmm2, %xmm2
        movq    %rbp, %r9
        leaq    (%rbp,%r13), %r10
        leaq    (%r11,%r15), %rax

.L2js:  cmpq    %r10, %r9
        jae     .L2jsd
        movsd   (%r9), %xmm3
        mulsd   (%rax), %xmm3
        addsd   %xmm3, %xmm2
        addq    $8, %r9
        addq    %r12, %rax
        jmp     .L2js

.L2jsd: movsd   (%rdx,%r15), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rdx,%r15)
        addq    $8, %r15
        jmp     .L2sc

.L2next:
        addq    %r13, %rbp              /* next tmp row */
        addq    %r12, %rdx              /* next D row   */
        jmp     .L2i

.L2done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
