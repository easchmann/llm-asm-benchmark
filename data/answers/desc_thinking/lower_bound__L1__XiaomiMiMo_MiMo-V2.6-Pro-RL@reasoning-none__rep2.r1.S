    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # SysV args:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Fast path: process 8 queries at a time using AVX2 if n is large.
    cmpq    $1024, %rdi
    jl      .Lscalar_setup

    # Registers:
    #   rdi = n                 (constant)
    #   rsi = sorted            (constant)
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    #   rax = sorted + n*8      (constant)  -- for cmpgt range check
    #   r10 = t (index)
    #   r11 = keys + t*8
    #   r13 = idx  + t*8
    #   rsp = result vector (4 x u64)

    # some constants we'll need in ymm registers
    #   ymm0 = 1                (Step)
    #   ymm1 = 0                (Center)
    #   ymm2 = delta + 0.5      (Nbunch), floats
    #   ymm4 = k                (count passes)
    leaq    (%rsi,%rdi,8), %rax

    xorq    %r10, %r10

    vmovq   %rdi, %xmm0
    vcvtusi2sd %rdi, %xmm3, %xmm3     # double(n) - n is at least 1024 here
    vsqrtsd %xmm3, %xmm3, %xmm3       # sqrt(n)
    vmovddup %xmm3, %xmm3
    vcvtpd2ps %xmm3, %xmm2            # <= 4 mb zeros
    vbroadcastss %xmm2, %ymm2         # ymm2 = sqrt(n) as f32

    vmovdqa .Lstep(%rip), %ymm0
    vpaddq  %ymm2, %ymm2, %ymm2-independent  # BLOCKER


