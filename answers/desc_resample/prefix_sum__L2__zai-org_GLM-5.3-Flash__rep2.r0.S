# void prefix_sum(long n, const long *a, long *out)
# out_i = a_0 + ... + a_i   (inclusive prefix sum)
#
# Strategy: SIMD over int64 lanes using AVX2, 4 elements per iteration
# (one 256-bit vector), with a broadcast carry across blocks.
#
# Within a block v = [v0, v1, v2, v3]:
#   t = v + shift1(v)  ->  [v0,          v0+v1,        v1+v2,        v2+v3]
#   t = t + shift2(t)  ->  [v0,          v0+v1,        v0+v1+v2,     v0+v1+v2+v3]
# Then out = t + carry, where carry (broadcast in all lanes) is the total
# prefix sum of all preceding blocks.  New carry = carry + lane3 sum
# (extracted by permuting lane3 into all lanes).
#
# shift1(x): dest[i] = src[i-1], dest[0] = 0   (vpermq + vpblendd with zero)
# shift2(x): dest[i] = src[i-2], dest[<=1] = 0 (vpermq + vpblendd with zero)

    .text
    .globl  prefix_sum
    .align  16
    .type   prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     r8, rdi
    shr     r8, 2                   # r8 = number of full 4-element blocks (n/4)

    vpxor   xmm4, xmm4, xmm4        # zero vector for lane-masking
    vpxor   xmm3, xmm3, xmm3        # carry = 0 (broadcast in all lanes)

    test    r8, r8
    jz      .Ltail_prep

    # iterate over blocks from last to first so the pointer just walks down
    lea     r9,  [rsi + r8*8*4 - 32]    # &a[(n/4)*4 - 4]
    lea     r10, [rdx + r8*8*4 - 32]    # &out[(n/4)*4 - 4]

.Lloop:
    vmovdqu xmm1, [r9]              # v = [v0, v1, v2, v3]

    # ---- shift1 with zeroed lane0 ----
    vpermq  xmm2, xmm1, 0x90        # [v0, v0, v1, v2]
    vpblendd xmm2, xmm2, xmm4, 0x0C # [0,  v0, v1, v2]
    vpaddq  xmm1, xmm1, xmm2        # [v0, v0+v1, v1+v2, v2+v3]

    # ---- shift2 with zeroed lanes 0,1 ----
    vpermq  xmm2, xmm1, 0x40        # [t0, t0, t0, t1]
    vpblendd xmm2, xmm2, xmm4, 0x30 # [0,  0,  t0, t1]
    vpaddq  xmm1, xmm1, xmm2        # [v0, v0+v1, v0+v1+v2, v0+...+v3]

    # ---- add carry from previous blocks ----
    vpaddq  xmm1, xmm1, xmm3        # inclusive prefix sums for this block
    vmovdqu [r10], xmm1

    # ---- new carry = broadcast of lane 3 (total so far) ----
    vpermq  xmm3, xmm1, 0xFF        # all lanes = total sum up to this block

    sub     r9, 32
    sub     r10, 32
    dec     r8
    jnz     .Lloop

.Ltail_prep:
    # remaining elements: count = n & 3, starting index = n & ~3
    mov     rcx, rdi
    and     rcx, 3
    jz      .Ldone

    mov     r8, rdi
    and     r8, -4                  # index of first tail element
    lea     r9,  [rsi + r8*8]
    lea     r10, [rdx + r8*8]

    vmovq   r11, xmm3               # carry scalar (all lanes identical)

.Ltail:
    add     r11, [r9]
    mov     [r10], r11
    add     r9, 8
    add     r10, 8
    dec     rcx
    jnz     .Ltail

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum
