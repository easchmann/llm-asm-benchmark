    .text
    .globl nrm2
    .type nrm2, @function
    .size nrm2, .-nrm2

nrm2:
    # rdi = n, rsi = x (double*)
    # Returns: xmm0 = sqrt(sum(x[i]^2))
    # Uses only caller-saved registers: rcx, rdx, r8, xmm0, xmm1

    testq   %rdi, %rdi
    jle     .Lzero

    movq    %rdi, %rcx            # rcx = n
    movq    %rsi, %rdx            # rdx = pointer into x

    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0 (accumulator)

    # --- Vector loop: 4 doubles per iteration ---
    movq    %rcx, %r8
    shrq    $2, %r8
    jz      .Lscalar

.Lvec:
    vmovupd 0(%rdx), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $32, %rdx
    decq    %r8
    jg      .Lvec

    # --- Scalar loop: remaining n%4 elements ---
.Lscalar:
    movq    %rcx, %r8
    andq    $3, %r8
    jz      .Lhsum

.Lscalar_loop:
    vmovsd  0(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

    # --- Horizontal sum of ymm0 ---
.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vshufpd $0x1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0

    vsqrtpd %xmm0, %xmm0
    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
