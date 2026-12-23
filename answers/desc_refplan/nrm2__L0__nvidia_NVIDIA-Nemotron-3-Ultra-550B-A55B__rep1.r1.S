.code64
.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Returns double in xmm0

    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (largest multiple of 4 <= n)
    xorq    %rcx, %rcx            # rcx = i = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_done         # if i >= n_aligned, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1 # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1    # square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $4, %rcx               # i += 4
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce ymm0 (4 lanes) to xmm0[0]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = low + high (2 lanes)
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add: xmm0[0] = sum of 2 lanes

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lscalar_done          # if i >= n, exit scalar loop

    vmovsd  (%rsi, %rcx, 8), %xmm1 # load double
    vmulsd  %xmm1, %xmm1, %xmm1    # square
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate scalar
    incq    %rcx                   # i += 1
    jmp     .Lscalar_loop

.Lscalar_done:
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt of low lane
    vzeroupper                     # clean upper YMM state for ABI
    ret

.size nrm2, .-nrm2
