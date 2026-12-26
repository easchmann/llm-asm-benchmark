# dot(long n, const double *x, const double *y) -> double
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# Registers on entry:
#   %rdi = n   (>= 1)
#   %rsi = x
#   %rdx = y
# Return value produced in %xmm0.
#
# Strategy:
#   - Main loop processes 4 doubles per iteration with AVX (VEX-encoded
#     256-bit) instructions; loads are unaligned (vmovupd), so no
#     alignment assumptions are made about the caller's arrays.
#   - Remaining n % 4 elements are handled with scalar VEX-encoded
#     vmovsd / vmulsd / vaddsd in a tail loop.
#   - Only volatile (caller-saved) registers are used, so no stack
#     frame and no callee-saved register spills are needed.

    .text
    .globl  dot
    .type   dot, @function

dot:
    # --- Compute loop trip counts from the original n ------------------
    movq    %rdi, %rcx              # rcx = n
    shrq    $2, %rcx                # rcx = floor(n / 4)  (full vector iterations)
    movq    %rdi, %r10
    andq    $3, %r10                # r10 = n & 3        (remaining elements)

    # --- Initialize accumulators ---------------------------------------
    vxorpd  %ymm6, %ymm6, %ymm6     # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar (tail) accumulator = 0

    # --- Main vector loop: 4 doubles per iteration ---------------------
    testq   %rcx, %rcx
    jz      .Ltail_start
.Lvec_loop:
    vmovupd (%rsi), %ymm0           # load x[i..i+3]   (unaligned OK)
    vmovupd (%rdx), %ymm1           # load y[i..i+3]   (unaligned OK)
    vmulpd  %ymm1, %ymm0, %ymm0     # elementwise products
    vaddpd  %ymm0, %ymm6, %ymm6     # accumulate into running sum
    addq    $32, %rsi               # advance x by 4 doubles
    addq    $32, %rdx               # advance y by 4 doubles
    decq    %rcx
    jnz     .Lvec_loop

    # --- Scalar tail loop: remaining n % 4 elements --------------------
.Ltail_start:
    testq   %r10, %r10
    jz      .Lmerge
.Ltail_loop:
    vmovsd  (%rsi), %xmm0           # load x[i]
    vmovsd  (%rdx), %xmm1           # load y[i]
    vmulsd  %xmm1, %xmm0, %xmm0     # product
    vaddsd  %xmm0, %xmm2, %xmm2     # accumulate into tail sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r10
    jnz     .Ltail_loop

    # --- Horizontal reduction of the vector accumulator ----------------
    # ymm6 = [a, b | c, d]
.Lmerge:
    vextractf128 $1, %ymm6, %xmm1   # xmm1 = [c, d]
    vaddpd  %xmm1, %xmm6, %xmm0     # xmm0 = [a+c, b+d]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [b+d, b+d]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = (a+c) + (b+d)
    vaddsd  %xmm2, %xmm0, %xmm0     # add scalar tail sum

    vzeroupper                        # clear upper YMM bits before returning
    ret

    .size   dot, .-dot
