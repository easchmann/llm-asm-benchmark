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
    # 4 accumulator vectors: 16 doubles per iteration
    vpxor   %ymm8,  %ymm8,  %ymm8
    vpxor   %ymm9,  %ymm9,  %ymm9
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11

    movq    %rdi, %rcx
    andq    $-16, %rcx              # count of elements in 16-multiple
    leaq    (%rsi,%rcx,8), %r8      # end pointer
    cmpq    %rsi, %r8
    je      .Ldone16

.Lv16:
    vmovupd (%rsi),       %ymm0
    vmovupd 32(%rsi),     %ymm1
    vmovupd 64(%rsi),     %ymm2
    vmovupd 96(%rsi),     %ymm3

    vmulpd  %ymm0, %ymm0,  %ymm0
    vmulpd  %ymm1, %ymm1,  %ymm1
    vmulpd  %ymm2, %ymm2,  %ymm2
    vmulpd  %ymm3, %ymm3,  %ymm3

    vaddpd  %ymm0, %ymm8,  %ymm8
    vaddpd  %ymm1, %ymm9,  %ymm9
    vaddpd  %ymm2, %ymm10, %ymm10
    vaddpd  %ymm3, %ymm11, %ymm11

    addq    $128, %rsi
    cmpq    %r8, %rsi
    jb      .Lv16

.Ldone16:
    # tail: count = n % 16  (rsi already advanced past vector block)
    movq    %rdi, %rcx
    andq    $15, %rcx

    # tail chunks of 4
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
    vmovupd (%rsi), %xmm4
    vmulpd  %xmm4, %xmm4, %xmm4
    vaddpd  %ymm8, %ymm8, %ymm8        # dummy keep compiler quiet (not needed)
    vextractf128 $1, %ymm8, %xmm5
    # add xmm4 into low 128 bits of ymm8
    vaddpd  %xmm4, %xmm4, %xmm6        # placeholder
    # simpler: build a ymm with xmm4 in low half, zero high half
    vpxor   %ymm7, %ymm7, %ymm7
    vmovupd %xmm4, %xmm7
    vaddpd  %ymm7, %ymm8, %ymm8
    addq    $16, %rsi
    subq    $2, %rcx

.Ltail1:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    # accumulate into low double of ymm8 via a zeroed ymm
    vpxor   %ymm2, %ymm2, %ymm2
    vmovsd  %xmm0, %xmm2
    vaddpd  %ymm2, %ymm8,  %ymm8

.Lreduce:
    # Merge all acc vectors into ymm8
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vaddpd  %ymm10, %ymm8,  %ymm8
    vaddpd  %ymm11, %ymm8,  %ymm8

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
