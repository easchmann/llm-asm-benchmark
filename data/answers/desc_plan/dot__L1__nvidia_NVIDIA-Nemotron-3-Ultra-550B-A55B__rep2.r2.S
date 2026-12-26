.section .text
.global dot
.type dot, @function

dot:
    # RDI = n (long)
    # RSI = x (const double*)
    # RDX = y (const double*)
    # Return value in XMM0

    # Compute vector loop count: RCX = n / 4
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n >> 2
    testq   %rcx, %rcx
    jz      .Lremainder             # if n < 4, skip vector loop

    # Initialize byte offset and vector accumulator
    xorq    %rax, %rax              # rax = 0 (byte offset)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (4 packed doubles)

.Lvec_loop:
    vmovupd (%rsi, %rax), %ymm1     # load 4 doubles from x
    vmovupd (%rdx, %rax), %ymm2     # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm1     # multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rax               # advance by 4 * 8 = 32 bytes
    decq    %rcx
    jnz     .Lvec_loop

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1   # extract high 128 bits
    vaddpd  %xmm0, %xmm1, %xmm0     # add low and high 128 bits
    vmovhlps %xmm0, %xmm1           # move high 64 bits of xmm0 to low 64 bits of xmm1
    addsd   %xmm1, %xmm0            # final sum in xmm0[63:0]

.Lremainder:
    # Compute remainder count: r8 = n % 4
    movq    %rdi, %r8
    andq    $3, %r8                 # r8 = n & 3
    testq   %r8, %r8
    jz      .Lreturn                # no remainder

.Lscalar_loop:
    movsd   (%rsi, %rax), %xmm1     # load one double from x
    mulsd   (%rdx, %rax), %xmm1     # multiply with y
    addsd   %xmm1, %xmm0            # accumulate
    addq    $8, %rax                # advance by 8 bytes
    decq    %r8
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
