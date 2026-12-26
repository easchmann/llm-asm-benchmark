        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp                /* rbx r12-r15 callee-saved */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* entry: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
           r8=tmp r9=A  8(%rsp_orig)=B 16(..)=C 24(..)=D
           after 6 pushes: 64(%rsp)=B 72(%rsp)=C 80(%rsp)=D          */
        movq    %rdi, %rbp          /* ni */
        movq    %rsi, %rbx          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* nl */
        movq    %r8,  %r12          /* tmp base */
        movq    %r8,  %r13          /* tmp row pointer (running) */
        /* r9 stays the A row pointer (running) */

        vmovsd  %xmm0, %xmm7        /* alpha */
        vmovsd  %xmm1, %xmm8        /* beta */

        /* ======================================================
           Phase 1:  tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
           ====================================================== */
        movq    %rbp, %rdi          /* i counter = ni */
.Li1:
        /* --- zero the tmp row --- */
        movq    %r13, %rax
        movq    %rbx, %rcx
        shrq    $2, %rcx            /* nj/4 vector chunks */
        vpxor   %ymm0, %ymm0, %ymm0
        testq   %rcx, %rcx
        jz      .L1z_t
.L1z_v:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .L1z_v
.L1z_t:
        movq    %rbx, %rcx
        andq    $3, %rcx
        jz      .L1z_d
.L1z_s:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .L1z_s
.L1z_d:
        movq    64(%rsp), %rsi      /* B row pointer = B */
        movq    %r14, %rdx          /* k counter = nk */
.Lk1:
        /* s = alpha * A(i,k) */
        vmulsd  (%r9), %xmm7, %xmm6
        vbroadcastsd %xmm6, %ymm3

        /* tmp row += s * B row */
        movq    %r13, %rax          /* dest */
        movq    %rsi, %r10          /* src  */
        movq    %rbx, %r11          /* nj   */
        movq    %r11, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .L1a_t
.L1a_v:
        vmovupd (%rax), %ymm0
        vmovupd (%r10), %ymm1
        vmulpd  %ymm1, %ymm3, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %r10
        decq    %rcx
        jnz     .L1a_v
.L1a_t:
        andq    $3, %r11
        jz      .L1a_d
.L1a_s:
        vmovsd  (%rax), %xmm0
        vmovsd  (%r10), %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .L1a_s
.L1a_d:
        addq    $8, %r9             /* next A element */
        leaq    (%rsi,%rbx,8), %rsi /* next B row */
        decq    %rdx
        jnz     .Lk1

        leaq    (%r13,%rbx,8), %r13 /* next tmp row */
        decq    %rdi
        jnz     .Li1

        /* ======================================================
           Phase 2:  D(i,j) = beta*D(i,j) + sum_k tmp(i,k) * C(k,j)
           ====================================================== */
        movq    %r12, %r13          /* tmp row pointer = tmp base */
        movq    80(%rsp), %rax      /* D base */
        movq    %rbp, %rdi          /* i counter = ni */
.Li2:
        /* --- scale the D row by beta --- */
        movq    80(%rsp), %r8       /* reload: base + offset is cheap */
        movq    %rdi, %rcx          /* nothing to compute: use row pointer */
        /* reuse: D row pointer held in %r8 progressively? keep simple */

        movq    80(%rsp), %r8
        imulq   %r15, %rcx          /* not needed: see below */
        /* ---- correct row pointer ---- */

        .globl  mm2
