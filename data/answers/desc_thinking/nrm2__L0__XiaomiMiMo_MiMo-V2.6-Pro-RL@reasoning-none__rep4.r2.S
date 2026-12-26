.global nrm2
.text
nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)

    vzeroupper

    # If n is 0, return 0
    xorpd %xmm0, %xmm0
    test %rdi, %rdi
    jz .Lfinalize

    # Initialize accumulators
    # xmm4 = sum vector (2x 64-bit doubles)
    # xmm5 = sum vector (2x 64-bit doubles)
    # xmm6 = sum vector (1x 64-bit double)
    xorpd %xmm4, %xmm4
    xorpd %xmm5, %xmm5
    xorpd %xmm6, %xmm6

    # Set up end pointer
    lea (,%rdi,8), %rcx
    add %rsi, %rcx        # rcx = x + n*8 = end pointer

    # Check alignment and vectorize
    cmp $4, %rdi
    jl .Lscalar_tail

    # Handle unaligned start (up to 3 elements) so we can align to 32 bytes
    # (Optional, but let's just use unaligned loads safely instead of forcing align)

.Lvector4_loop:
    vmovupd (%rsi), %xmm0
    vmovhpd 8(%rsi), %xmm0, %xmm0 # This only loaded 2 elements, let's use full xmm0 (4x doubles? No, xmm is 128-bit = 2x doubles)

Wait! XMM registers hold 2 doubles (128 bits). YMM holds 4 doubles (256 bits).
Let's use YMM registers for 4x doubles (32 bytes).
If `n` is large, use YMM. Tail using XMM and scalars.

Let's adjust the strategy to correctly process in blocks of 4 using YMM, and scalar/SSE for the rest.

