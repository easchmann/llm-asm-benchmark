# void prefix_sum(long n, const long *a, long *out)
# out_i = sum_{j<=i} a_j  (inclusive prefix sum), for 0 <= i < n
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX2. No AVX-512. No function calls. No stack frame.
#
# Inputs: rdi = n (n >= 1), rsi = a, rdx = out (a and out do not overlap).

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rcx = number of full 4-element blocks = n >> 2
    mov     rcx, rdi
    shr     rcx, 2

    # r8 = tail element count = n & 3
    mov     r8, rdi
    and     r8, 3

    # rax = scalar running carry (prefix sum of all fully processed elements)
    xor     eax, eax

    # Main vector loop is skipped entirely when n < 4.
    test    rcx, rcx
    jz      .Ltail

.Lblock_loop:
    # Load block a[i .. i+3] (unaligned 32-byte load)
    vmovdqu ymm0, [rsi]

    # Broadcast carry c = sum of a[0 .. i-1] into all 64-bit lanes
    vmovq       xmm1, rax
    vbroadcastsd ymm2, xmm1

    # Block now holds: [c+a0, c+a1, c+a2, c+a3]
    vpaddq  ymm0, ymm0, ymm2

    # In-register inclusive prefix scan across the four 64-bit lanes.
    # x0..x3 denote the current lane values.
    vpermq  ymm1, ymm0, 0xA0        # ymm1 = [x0, x0, x2, x2]
    vpaddq  ymm1, ymm0, ymm1        # ymm1 = [2x0, x0+x1, 2x2, x2+x3]
    vpblendd ymm0, ymm0, ymm1, 0xCC # ymm0 = [x0, x0+x1, x2, x2+x3]

    vpermq  ymm1, ymm0, 0x55        # ymm1 = [s1, s1, s1, s1], s1 = x0+x1
    vpaddq  ymm1, ymm0, ymm1        # ymm1 = [x0+s1, 2*s1, s1+x2, s1+x3]
    vpblendd ymm0, ymm0, ymm1, 0xF0 # ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
                                    # with carry included => out_i .. out_i+3

    # New carry = out_i+3 (last lane of the finished block)
    vextracti128 xmm0, ymm0, 1      # xmm0 = [out_i+2, out_i+3]
    vpextrq rax, xmm0, 1            # rax  = out_i+3

    # Store the finished block (unaligned 32-byte store)
    vmovdqu [rdx], ymm0

    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lblock_loop

.Ltail:
    # Handle n mod 4 scalar elements, continuing from the carry in rax.
    test    r8, r8
    jz      .Ldone
.Ltail_loop:
    add     rax, [rsi]
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, . - prefix_sum
