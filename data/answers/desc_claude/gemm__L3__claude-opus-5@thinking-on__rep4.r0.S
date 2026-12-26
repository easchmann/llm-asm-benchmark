/* gemm: C = alpha*A*B + beta*C
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   A : ni x nk (row major)
 *   B : nk x nj (row major)
 *   C : ni x nj (row major)
 *
 * Arguments:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy:
 *   - loop over k in panels of KC (so that the B panel stays in cache),
 *     the first panel applies beta to C, later panels use beta = 1.0
 *   - register blocking 4 rows x 8 columns (8 ymm accumulators),
 *     tails: 4x4, 4x1, 1x8, 1x4, 1x1
 *   - only SSE2/AVX/AVX2 instructions (no FMA, no AVX-512)
 *
 * Stack frame (rsp relative):
 *    0 : alpha broadcast (4 doubles)
 *   32 : beta  broadcast (4 doubles)
 *   64 : C base pointer
 *   72 : remaining k
 *   80 : A panel base pointer
 *   88 : ni
 *
 * Register usage in the loops:
 *   rdi = rows left          rsi = nj
 *   rdx = k count of panel   rcx = A row base (of current row block)
 *   r8  = C row base         r9  = B panel base
 *   rbp = B block pointer    r11 = C block pointer   r12 = columns left
 *   r13 = nk*8               r14 = nj*8
 *   rax, rbx, r15, r10 = scratch inside the micro kernel
 */

    .text
    .globl  gemm
    .type   gemm, @function

/* ------------------------------------------------------------------ */
/* 4 rows x (nv*4 or 1) columns micro kernel                           */
/* ------------------------------------------------------------------ */
.macro KER4 nv, id
.if \nv == 2
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
.else
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
.endif
    movq    %rcx, %rbx                  /* A ptr rows 0/1 */
    leaq    (%rcx,%r13,2), %r15         /* A ptr rows 2/3 */
    movq    %rbp, %rax                  /* B ptr          */
    movq    %rdx, %r10                  /* k counter      */
.Lk4_\id\()_\nv:
.if \nv == 2
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vbroadcastsd (%rbx), %ymm10
    vbroadcastsd (%rbx,%r13), %ymm11
    vbroadcastsd (%r15), %ymm12
    vbroadcastsd (%r15,%r13), %ymm13
    vmulpd  %ymm8, %ymm10, %ymm14
    vmulpd  %ymm9, %ymm10, %ymm15
    vaddpd  %ymm14, %ymm0, %ymm0
    vaddpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm11, %ymm14
    vmulpd  %ymm9, %ymm11, %ymm15
    vaddpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm8, %ymm12, %ymm14
    vmulpd  %ymm9, %ymm12, %ymm15
    vaddpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm8, %ymm13, %ymm14
    vmulpd  %ymm9, %ymm13, %ymm15
    vaddpd  %ymm14, %ymm6, %ymm6
    vaddpd  %ymm15, %ymm7, %ymm7
.elseif \nv == 1
    vmovupd (%rax), %ymm8
    vbroadcastsd (%rbx), %ymm10
    vbroadcastsd (%rbx,%r13), %ymm11
    vbroadcastsd (%r15), %ymm12
    vbroadcastsd (%r15,%r13), %ymm13
    vmulpd  %ymm8, %ymm10, %ymm14
    vmulpd  %ymm8, %ymm11, %ymm15
    vaddpd  %ymm14, %ymm0, %ymm0
    vaddpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm12, %ymm14
    vmulpd  %ymm8, %ymm13, %ymm15
    vaddpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm15, %ymm3, %ymm3
.else
    vmovsd  (%rax), %xmm8
    vmovsd  (%rbx), %xmm10
    vmovsd  (%rbx,%r13), %xmm11
    vmovsd  (%r15), %xmm12
    vmovsd  (%r15,%r13), %xmm13
    vmulsd  %xmm8, %xmm10, %xmm14
    vmulsd  %xmm8, %xmm11, %xmm15
    vaddsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm12, %xmm14
    vmulsd  %xmm8, %xmm13, %xmm15
    vaddsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm15, %xmm3, %xmm3
.endif
    addq    $8, %rbx
    addq    $8, %r15
    addq    %r14, %rax
    decq    %r10
    jne     .Lk4_\id\()_\nv

    /* ---- C update: C = beta*C + alpha*acc ---- */
    leaq    (%r11,%r14), %rax           /* row 1 */
    leaq    (%r11,%r14,2), %rbx         /* row 2 */
    leaq    (%rbx,%r14), %r15           /* row 3 */
.if \nv == 2
    vmulpd  (%rsp), %ymm0, %ymm0
    vmulpd  (%rsp), %ymm1, %ymm1
    vmulpd  (%rsp), %ymm2, %ymm2
    vmulpd  (%rsp), %ymm3, %ymm3
    vmulpd  (%rsp), %ymm4, %ymm4
    vmulpd  (%rsp), %ymm5, %ymm5
    vmulpd  (%rsp), %ymm6, %ymm6
    vmulpd  (%rsp), %ymm7, %ymm7

    vmovupd (%r11), %ymm8
    vmovupd 32(%r11), %ymm9
    vmulpd  32(%rsp), %ymm8, %ymm8
    vmulpd  32(%rsp), %ymm9, %ymm9
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)

    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vmulpd  32(%rsp), %ymm8, %ymm8
    vmulpd  32(%rsp), %ymm9, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    vmovupd %ymm2, (%rax)
    vmovupd %ymm3, 32(%rax)

    vmovupd (%rbx), %ymm8
    vmovupd 32(%rbx), %ymm9
    vmulpd  32(%rsp), %ymm8, %ymm8
    vmulpd  32(%rsp), %ymm9, %ymm9
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    vmovupd %ymm4, (%rbx)
    vmovupd %ymm5, 32(%rbx)

    vmovupd (%r15), %ymm8
    vmovupd 32(%r15), %ymm9
    vmulpd  32(%rsp), %ymm8, %ymm8
    vmulpd  32(%rsp), %ymm9, %ymm9
    vaddpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm9, %ymm7, %ymm7
    vmovupd %ymm6, (%r15)
    vmovupd %ymm7, 32(%r15)
.elseif \nv == 1
    vmulpd  (%rsp), %ymm0, %ymm0
    vmulpd  (%rsp), %ymm1, %ymm1
    vmulpd  (%rsp), %ymm2, %ymm2
    vmulpd  (%rsp), %ymm3, %ymm3

    vmovupd (%r11), %ymm8
    vmulpd  32(%rsp), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    vmovupd (%rax), %ymm8
    vmulpd  32(%rsp), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)

    vmovupd (%rbx), %ymm8
    vmulpd  32(%rsp), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx)

    vmovupd (%r15), %ymm8
    vmulpd  32(%rsp), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    vmovupd %ymm3, (%r15)
.else
    vmulsd  (%rsp), %xmm0, %xmm0
    vmulsd  (%rsp), %xmm1, %xmm1
    vmulsd  (%rsp), %xmm2, %xmm2
    vmulsd  (%rsp), %xmm3, %xmm3

    vmovsd  (%r11), %xmm8
    vmulsd  32(%rsp), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    vmovsd  (%rax), %xmm8
    vmulsd  32(%rsp), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    vmovsd  (%rbx), %xmm8
    vmulsd  32(%rsp), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)

    vmovsd  (%r15), %xmm8
    vmulsd  32(%rsp), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15)
.endif
.endm

/* ------------------------------------------------------------------ */
/* 1 row x (nv*4 or 1) columns micro kernel                            */
/* ------------------------------------------------------------------ */
.macro KER1 nv, id
.if \nv == 2
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
.elseif \nv == 1
    vxorpd  %ymm0, %ymm0, %ymm0
.else
    vxorpd  %xmm0, %xmm0, %xmm0
.endif
    movq    %rcx, %rbx
    movq    %rbp, %rax
    movq    %rdx, %r10
.Lk1_\id\()_\nv:
.if \nv == 2
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vbroadcastsd (%rbx), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm14
    vmulpd  %ymm9, %ymm10, %ymm15
    vaddpd  %ymm14, %ymm0, %ymm0
    vaddpd  %ymm15, %ymm1, %ymm1
.elseif \nv == 1
    vmovupd (%rax), %ymm8
    vbroadcastsd (%rbx), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
.else
    vmovsd  (%rax), %xmm8
    vmovsd  (%rbx), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm14
    vaddsd  %xmm14, %xmm0, %xmm0
.endif
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r10
    jne     .Lk1_\id\()_\nv

.if \nv == 2
    vmulpd  (%rsp), %ymm0, %ymm0
    vmulpd  (%rsp), %ymm1, %ymm1
    vmovupd (%r11), %ymm8
    vmovupd 32(%r11), %ymm9
    vmulpd  32(%rsp), %ymm8, %ymm8
    vmulpd  32(%rsp), %ymm9, %ymm9
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)
.elseif \nv == 1
    vmulpd  (%rsp), %ymm0, %ymm0
    vmovupd (%r11), %ymm8
    vmulpd  32(%rsp), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
.else
    vmulsd  (%rsp), %xmm0, %xmm0
    vmovsd  (%r11), %xmm8
    vmulsd  32(%rsp), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
.endif
.endm

/* ------------------------------------------------------------------ */
/* loop over the columns of the current row block                      */
/* ------------------------------------------------------------------ */
.macro JLOOP rows, id
    movq    %rsi, %r12                  /* columns left */
    movq    %r8, %r11                   /* C block ptr  */
    movq    %r9, %rbp                   /* B block ptr  */
.Lja_\id:
    cmpq    $8, %r12
    jl      .Ljb_\id
.if \rows == 4
    KER4    2, \id
.else
    KER1    2, \id
.endif
    addq    $64, %r11
    addq    $64, %rbp
    subq    $8, %r12
    jmp     .Lja_\id
.Ljb_\id:
    cmpq    $4, %r12
    jl      .Ljc_\id
.if \rows == 4
    KER4    1, \id
.else
    KER1    1, \id
.endif
    addq    $32, %r11
    addq    $32, %rbp
    subq    $4, %r12
.Ljc_\id:
    testq   %r12, %r12
    je      .Ljd_\id
.Lje_\id:
.if \rows == 4
    KER4    0, \id
.else
    KER1    0, \id
.endif
    addq    $8, %r11
    addq    $8, %rbp
    decq    %r12
    jne     .Lje_\id
.Ljd_\id:
.endm

/* ------------------------------------------------------------------ */

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    /* broadcast alpha and beta into the frame */
    vbroadcastsd %xmm0, %ymm2
    vmovupd %ymm2, (%rsp)
    vbroadcastsd %xmm1, %ymm3
    vmovupd %ymm3, 32(%rsp)

    movq    %rcx, 64(%rsp)              /* C base    */
    movq    %r8,  80(%rsp)              /* A panel   */
    movq    %rdi, 88(%rsp)              /* ni        */
    movq    %rdx, 72(%rsp)              /* k left    */

    movq    %rsi, %r14
    shlq    $3, %r14                    /* nj*8 */
    movq    %rdx, %r13
    shlq    $3, %r13                    /* nk*8 */
    /* r9 already holds B */

/* ---------------- loop over k panels ---------------- */
.Lkpanel:
    movq    72(%rsp), %rax
    cmpq    $128, %rax
    jle     .Lklast
    movq    $128, %rdx
    jmp     .Lkgo
.Lklast:
    movq    %rax, %rdx
.Lkgo:
    movq    88(%rsp), %rdi              /* rows left */
    movq    64(%rsp), %r8               /* C row     */
    movq    80(%rsp), %rcx              /* A row     */

/* ---- 4 rows at a time ---- */
.Li4:
    cmpq    $4, %rdi
    jl      .Li1chk
    JLOOP   4, 1
    leaq    (%r8,%r14,4), %r8
    leaq    (%rcx,%r13,4), %rcx
    subq    $4, %rdi
    jmp     .Li4

/* ---- remaining rows one by one ---- */
.Li1chk:
    testq   %rdi, %rdi
    je      .Lpaneldone
.Li1:
    JLOOP   1, 2
    addq    %r14, %r8
    addq    %r13, %rcx
    decq    %rdi
    jne     .Li1

.Lpaneldone:
    movq    72(%rsp), %rax
    subq    %rdx, %rax
    movq    %rax, 72(%rsp)
    je      .Ldone

    /* advance A panel by kc columns */
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %rax, 80(%rsp)
    /* advance B panel by kc rows */
    movq    %rdx, %rax
    imulq   %r14, %rax
    addq    %rax, %r9
    /* beta is already applied -> use 1.0 from now on */
    vmovupd .LC_one(%rip), %ymm8
    vmovupd %ymm8, 32(%rsp)
    jmp     .Lkpanel

.Ldone:
    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm

    .section .rodata
    .align  32
.LC_one:
    .double 1.0, 1.0, 1.0, 1.0
