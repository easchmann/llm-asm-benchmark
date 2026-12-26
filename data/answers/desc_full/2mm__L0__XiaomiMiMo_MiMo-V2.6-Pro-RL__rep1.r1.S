/*
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D);
 *
 *  tmp = alpha * A * B           (ni x nk) * (nk x nj)  -> ni x nj
 *  D   = beta  * D + tmp * C     (ni x nj) * (nj x nl)  -> ni x nl
 *
 *  GNU assembler, AT&T syntax, x86-64 System V ABI.
 */

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    /* ---- Prologue ---------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                   /* scratch: alpha, beta, tmp base */
                                        /* after 6 pushes + 32 bytes:     */
                                        /*   88(%rsp)=B  96(%rsp)=C       */
                                        /*  104(%rsp)=D                    */

    vmovsd  %xmm0, (%rsp)               /* alpha */
    vmovsd  %xmm1, 8(%rsp)              /* beta  */
    movq    %r8, 16(%rsp)               /* tmp base (needed in phase 2)   */

    /* permanent (through both phases)                                   */
    movq    %rsi, %r12                  /* nj                            */
    movq    %rdx, %r13                  /* nk                            */
    movq    %rcx, %r14                  /* nl                            */
    movq    %rdi, %r15                  /* ni                            */

    /* ==================================================================
     * Phase 1:  tmp = alpha * A * B
     *   i -> (block of 8 columns of j) -> k
     *   every lane accumulates in increasing k order, exactly as the C
     *   code does (mul, then add), so results are bit-identical.
     * ================================================================== */
    movq    %r8, %rbx                   /* rbx: tmp write ptr (runs on)   */
    movq    %r9, %rsi                   /* rsi: A row pointer             */
    movq    88(%rsp), %r8               /* r8 : B base                    */
    vbroadcastsd (%rsp), %ymm7          /* ymm7 = alpha                   */
    movq    %r15, %rbp                  /* i counter                      */

.L_i1:
    movq    %r8, %rdx                   /* rdx: B block pointer (j off)   */
    movq    %r12, %rdi                  /* rdi: columns still to do       */
.L_b1:
    testq   %rdi, %rdi
    jle     .L_i1_next
    cmpq    $8, %rdi
    jl      .L_b1_tail

    /* ---- full 8 column block ---- */
    movq    %rsi, %r10                  /* r10: A row pointer (over k)    */
    movq    %rdx, %r11                  /* r11: B row pointer (over k)    */
    movq    %r13, %r9                   /* r9 : k counter = nk            */
    vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0.0                     */
    vxorpd  %ymm1, %ymm1, %ymm1         /* acc1 = 0.0                     */
    testq   %r9, %r9
    jle     .L_k1_done
.L_k1:
    vbroadcastsd (%r10), %ymm2          /* A[i,k]                         */
    vmulpd  %ymm7, %ymm2, %ymm2         /* alpha * A[i,k]                 */
    vmovupd (%r11), %ymm3               /* B[k][j .. j+3]                 */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd 32(%r11), %ymm3             /* B[k][j+4 .. j+7]               */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    addq    $8, %r10
    leaq    (%r11,%r12,8), %r11         /* next k row of B                */
    decq    %r9
    jg      .L_k1
.L_k1_done:
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm1, 32(%rbx)
    addq    $64, %rbx
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .L_b1

    /* ---- last, partially filled block (1..7 columns) ---- */
.L_b1_tail:
    movq    %rsi, %r10
    movq    %rdx, %r11
    movq    %r13, %r9
    movl    %edi, %eax                  /* eax = min(n, 4)                */
    cmpq    $4, %rax
    jle     .L_b1_c0
    movl    $4, %eax
.L_b1_c0:
    xorl    %ecx, %ecx                  /* ecx = n-4 (0 if n <= 4)        */
    cmpq    $4, %rdi
    jle     .L_b1_c1
    movl    %edi, %ecx
    subl    $4, %ecx
.L_b1_c1:
    leaq    mm2_masks(%rip), %rdx
    shlq    $2, %rax                    /* index*4, then scale 8 -> 32    */
    shlq    $2, %rcx
    vmovupd (%rdx,%rax,8), %ymm4        /* mask for columns j .. j+3      */
    vmovupd (%rdx,%rcx,8), %ymm5        /* mask for columns j+4 .. j+7    */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %r9, %r9
    jle     .L_k1t_done
.L_k1t:
    vbroadcastsd (%r10), %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vmaskmovpd (%r11), %ymm4, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmaskmovpd 32(%r11), %ymm5, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    addq    $8, %r10
    leaq    (%r11,%r12,8), %r11
    decq    %r9
    jg      .L_k1t
.L_k1t_done:
    vmaskmovpd %ymm0, %ymm4, (%rbx)
    vmaskmovpd %ymm1, %ymm5, 32(%rbx)
    leaq    (%rbx,%rdi,8), %rbx         /* skip the rest of this row      */
    xorl    %edi, %edi
    jmp     .L_b1

.L_i1_next:
    leaq    (%rsi,%r13,8), %rsi         /* next row of A                  */
    decq    %rbp
    jg      .L_i1

    /* ==================================================================
     * Phase 2:  D = beta * D + tmp * C
     *   i -> (block of 8 columns of j) -> k
     * ================================================================== */
    movq    104(%rsp), %rbx             /* rbx: D write pointer           */
    movq    16(%rsp), %rsi              /* rsi: tmp row pointer           */
    movq    96(%rsp), %r8               /* r8 : C base                    */
    vbroadcastsd 8(%rsp), %ymm6         /* ymm6 = beta                    */
    movq    %r15, %rbp                  /* i counter                      */

.L_i2:
    movq    %r8, %rdx                   /* rdx: C block pointer (j off)   */
    movq    %r14, %rdi                  /* rdi: columns still to do = nl  */
.L_b2:
    testq   %rdi, %rdi
    jle     .L_i2_next
    cmpq    $8, %rdi
    jl      .L_b2_tail

    /* ---- full 8 column block ---- */
    vmovupd (%rbx), %ymm0               /* D[i][j .. j+3]                 */
    vmovupd 32(%rbx), %ymm1             /* D[i][j+4 .. j+7]               */
    vmulpd  %ymm6, %ymm0, %ymm0         /* D *= beta                      */
    vmulpd  %ymm6, %ymm1, %ymm1
    movq    %rsi, %r10                  /* r10: tmp row pointer (over k)  */
    movq    %rdx, %r11                  /* r11: C row pointer (over k)    */
    movq    %r12, %r9                   /* r9 : k counter = nj            */
    testq   %r9, %r9
    jle     .L_k2_done
.L_k2:
    vbroadcastsd (%r10), %ymm2          /* tmp[i,k]                       */
    vmovupd (%r11), %ymm3               /* C[k][j .. j+3]                 */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd 32(%r11), %ymm3             /* C[k][j+4 .. j+7]               */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    addq    $8, %r10
    leaq    (%r11,%r14,8), %r11         /* next k row of C                */
    decq    %r9
    jg      .L_k2
.L_k2_done:
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm1, 32(%rbx)
    addq    $64, %rbx
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .L_b2

    /* ---- last, partially filled block (1..7 columns) ---- */
.L_b2_tail:
    movq    %rsi, %r10
    movq    %rdx, %r11
    movq    %r12, %r9
    movl    %edi, %eax
    cmpq    $4, %rax
    jle     .L_b2_c0
    movl    $4, %eax
.L_b2_c0:
    xorl    %ecx, %ecx
    cmpq    $4, %rdi
    jle     .L_b2_c1
    movl    %edi, %ecx
    subl    $4, %ecx
.L_b2_c1:
    leaq    mm2_masks(%rip), %rdx
    shlq    $2, %rax                    /* index*4, then scale 8 -> 32    */
    shlq    $2, %rcx
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmaskmovpd (%rbx), %ymm4, %ymm0     /* load valid part of D           */
    vmaskmovpd 32(%rbx), %ymm5, %ymm1
    vmulpd  %ymm6, %ymm0, %ymm0         /* D *= beta                      */
    vmulpd  %ymm6, %ymm1, %ymm1
    testq   %r9, %r9
    jle     .L_k2t_done
.L_k2t:
    vbroadcastsd (%r10), %ymm2
    vmaskmovpd (%r11), %ymm4, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmaskmovpd 32(%r11), %ymm5, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    addq    $8, %r10
    leaq    (%r11,%r14,8), %r11
    decq    %r9
    jg      .L_k2t
.L_k2t_done:
    vmaskmovpd %ymm0, %ymm4, (%rbx)
    vmaskmovpd %ymm1, %ymm5, 32(%rbx)
    leaq    (%rbx,%rdi,8), %rbx
    xorl    %edi, %edi
    jmp     .L_b2

.L_i2_next:
    leaq    (%rsi,%r12,8), %rsi         /* next row of tmp                */
    decq    %rbp
    jg      .L_i2

    /* ---- Epilogue --------------------------------------------------- */
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2

/*  Lane masks for vmaskmovpd; entry n selects the low n double lanes.
 *  The mask test is the sign bit of each double element.                    */
    .section .rodata, "a", @progbits
    .align 32
mm2_masks:
    .quad  0,  0,  0,  0               /* 0 lanes */
    .quad -1,  0,  0,  0               /* 1 lane  */
    .quad -1, -1,  0,  0               /* 2 lanes */
    .quad -1, -1, -1,  0               /* 3 lanes */
    .quad -1, -1, -1, -1               /* 4 lanes */

    .section .note.GNU-stack, "", @progbits
