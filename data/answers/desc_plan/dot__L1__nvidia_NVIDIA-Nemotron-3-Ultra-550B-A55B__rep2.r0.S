.section .text
.global dot
.type dot, @function

dot:
    # RDI = n (long)
    # RSI = x (const double*)
    # RDX = y (const double*)
    # Return value in XMM0

    # Compute vector loop count: RCX = n / 4
    mov     rcx, rdi
    shr     rcx, 2                # rcx = n >> 2
    test    rcx, rcx
    jz      .Lremainder           # if n < 4, skip vector loop

    # Initialize byte offset and vector accumulator
    xor     rax, rax              # rax = 0 (byte offset)
    vxorpd  ymm0, ymm0, ymm0      # ymm0 = 0 (4 packed doubles)

.Lvec_loop:
    vmovupd ymm1, [rsi + rax]     # load 4 doubles from x
    vmulpd  ymm1, ymm1, [rdx + rax] # multiply with 4 doubles from y
    vaddpd  ymm0, ymm0, ymm1      # accumulate
    add     rax, 32               # advance by 4 * 8 = 32 bytes
    dec     rcx
    jnz     .Lvec_loop

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 xmm1, ymm0, 1    # extract high 128 bits
    vaddpd     xmm0, xmm0, xmm1   # add low and high 128 bits
    vmovhlps   xmm1, xmm0         # move high 64 bits to low 64 bits of xmm1
    addsd      xmm0, xmm1         # final sum in xmm0[63:0]

.Lremainder:
    # Compute remainder count: r8 = n % 4
    mov     r8, rdi
    and     r8, 3                 # r8 = n & 3
    test    r8, r8
    jz      .Lreturn              # no remainder

.Lscalar_loop:
    movsd   xmm1, [rsi + rax]     # load one double from x
    mulsd   xmm1, [rdx + rax]     # multiply with y
    addsd   xmm0, xmm1            # accumulate
    add     rax, 8                # advance by 8 bytes
    dec     r8
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
