    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi: long n  (>= 1)
    # rsi: const double *x

    # ---------- scalar fallback for tiny n ----------
    cmpq    $8, %rdi
    jl      .Lscalar

    # ---------- vectorized path ----------
    # 6 accumulator vectors: 24 double lanes
    vpxor   %ymm8,  %ymm8,  %ymm8
    vpxor   %ymm9,  %ymm9,  %ymm9
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11
    vpxor   %ymm12, %ymm12, %ymm12
    vpxor   %ymm13, %ymm13, %ymm13

    movq    %rdi, %rcx
    movq    %rdi, %rbx
    andq    $-24, %rcx              # total bytes of 24-element blocks
    leaq    (%rsi,%rcx), %r8        # end of the 24-wide loop
    cmpq    %rsi, %r8
    je      .Ldone24

.Lv24:
    vmovupd (%rsi),      %ymm0
    vmovupd 32(%rsi),    %ymm1
    vmovupd 64(%rsi),    %ymm2
    vmovupd 96(%rsi),    %ymm3
    vmovupd 128(%rsi),   %ymm4
    vmovupd 160(%rsi),   %ymm5

    vmulpd  %ymm0, %ymm0,  %ymm0
    vmulpd  %ymm1, %ymm1,  %ymm1
    vmulpd  %ymm2, %ymm2,  %ymm2
    vmulpd  %ymm3, %ymm3,  %ymm3
    vmulpd  %ymm4, %ymm4,  %ymm4
    vmulpd  %ymm5, %ymm5,  %ymm5

    vaddpd  %ymm0, %ymm8,  %ymm8
    vaddpd  %ymm1, %ymm9,  %ymm9
    vaddpd  %ymm2, %ymm10, %ymm10
    vaddpd  %ymm3, %ymm11, %ymm11
    vaddpd  %ymm4, %ymm12, %ymm12
    vaddpd  %ymm5, %ymm13, %ymm13

    addq    $192, %rsi
    cmpq    %r8, %rsi
    jb      .Lv24

.Ldone24:
    # remaining count = n - processed
    movq    %rbx, %rcx
    addq    %rbx, %rbx              # n * 2  (hack: no, undo)
    movq    %rcx, %rbx              # rbx = n again
    # processed elements = (bytes in r8) / 8, i.e. n - (tail count)
    # price: tail count = n % 24
    movq    %rcx, %rdx
    movq    $0xaaaaaaaaaaaaaaab, %rax   # magic for /24 via mul on unsigned
    mulq    %rcx
    shrq    $5, %rdx                # rdx = n / 24
    movq    %rdx, %rax
    imulq   $24, %rax, %rax
    subq    %rax, %rcx              # rcx = n % 24

    # ---- tail: chunks of 4 doubles ----
    cmpq    $4, %rcx
    jl      .Ltail2
.Ltail4:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8,  %ymm8
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Ltail4

.Ltail2:
    cmpq    $2, %rcx
    jl      .Ltail1
    vmovupd (%rsi), %xmm0
    vmulpd  %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm8,  %xmm8
    addq    $16, %rsi
    subq    $2, %rcx

.Ltail1:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8,  %xmm8
    # note: vaddsd adds to low double of ymm8/xmm8, which is the
    # first lane of acc0 — that’s fine because we’re going to add
    # everything horizontally at the end anyway.

.Lreduce:
    # Merge all acc vectors into ymm8
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vaddpd  %ymm10, %ymm8,  %ymm8
    vaddpd  %ymm11, %ymm8,  %ymm8
    vaddpd  %ymm12, %ymm8,  %ymm8
    vaddpd  %ymm13, %ymm8,  %ymm8

    # Horizontal sum: ymm8 -> scalar
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8        # 2 doubles
    vunpckhpd %xmm8, %xmm8, %xmm9      # lane1 into lane0 of xmm9
    vaddsd  %xmm9, %xmm8, %xmm8        # scalar in low lane

    vsqrtsd %xmm8, %xmm8, %xmm0
    vzeroupper
    ret

.Lscalar:
    # n < 8: simple scalar loop
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rcx
    movq    %rsi, %r8
.Lsloop:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    decq    %rcx
    jnz     .Lsloop
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

