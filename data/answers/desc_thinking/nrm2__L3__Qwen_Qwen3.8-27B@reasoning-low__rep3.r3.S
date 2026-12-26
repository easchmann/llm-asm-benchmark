    .text
    .globl nrm2
    .type nrm2, @function
    .size nrm2, .-nrm2

nrm2:
    # Input:  rdi = n, rsi = x (double*)
    # Output: xmm0 = sqrt(sum(x[i]^2))
    #
    # Algorithm (scaled to avoid overflow/underflow):
    #   Pass 1: M = max |x[i]|
    #   Pass 2: s = sum ((x[i]/M)^2)
    #   Result: M * sqrt(s)

    movq    %rdi, %r12
    movq    %rsi, %r13
    testq   %r12, %r12
    jle     .Lzero

    # ========== PASS 1: Find M = max |x[i]| ==========
    movq    %r13, %r14
    vxorpd  %ymm0, %ymm0, %ymm0

    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lp1_scalar_setup

.Lp1_loop:
    vmovupd 0(%r14), %ymm2
    vandpd  %ymm1, %ymm2, %ymm2
    vmaxpd  %ymm0, %ymm2, %ymm0
    addq    $32, %r14
    decq    %rcx
    jg      .Lp1_loop

    # Horizontal max of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm2
    vmaxpd  %xmm0, %xmm2, %xmm0
    vshufpd $0x1, %xmm0, %xmm0, %xmm2
    vmaxpd  %xmm0, %xmm2, %xmm0
    jmp     .Lp1_scalar_setup

.Lp1_scalar_setup:
    movq    %r12, %rcx
    andq    $3, %rcx
    je      .Lp1_done

.Lp1_scalar:
    movsd   0(%r14), %xmm2
    vandpd  %xmm1, %xmm2, %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm0
    addq    $8, %r14
    decq    %rcx
    jne     .Lp1_scalar

.Lp1_done:
    # Check M == 0 or NaN
    vxorpd  %xmm1, %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lzero
    jz      .Lzero

    # ========== PASS 2: s = sum((x[i]/M)^2) ==========
    movabsq $0x3FF0000000000000, %rax
    movq    %rax, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1

    vbroadcastsd %xmm1, %ymm1

    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r13, %r14

    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lp2_scalar_setup

.Lp2_loop:
    vmovupd 0(%r14), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    addq    $32, %r14
    decq    %rcx
    jg      .Lp2_loop

    jmp     .Lp2_scalar_setup

.Lp2_scalar_setup:
    movq    %r12, %rcx
    andq    $3, %rcx
    je      .Lhsum

.Lp2_scalar:
    movsd   0(%r14), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    addq    $8, %r14
    decq    %rcx
    jne     .Lp2_scalar

.Lhsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm2
    vshufpd $0x1, %xmm2, %xmm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm2

    vsqrtpd %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0

    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
