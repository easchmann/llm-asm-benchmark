# prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums: out[i] = a[0] + ... + a[i].
#
# AVX2 blocked scan (4 qwords per iteration) + scalar tail.
# System V AMD64: n = RDI, a = RSI, out = RDX.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # Working registers (all caller-saved, no prologue needed):
    #   RSI : cursor into a
    #   RDX : cursor into out
    #   RAX : scalar running carry (prefix sum so far)
    #   RCX : 4-element block counter (vector loop)
    #   R8  : element counter for scalar tail
    #   YMM0 : current block / scanned sums
    #   YMM1, YMM2 : shifted/broadcast scan operands
    #   YMM3 : zero (for vpblendd masking)
    #   YMM4 : broadcast copy of the running carry s

    xor     %eax, %eax              # RAX = 0 (carry for the tail)
    vpxor   %ymm3, %ymm3, %ymm3     # YMM3 = 0
    vpxor   %ymm4, %ymm4, %ymm4     # YMM4 = broadcast carry = 0

    mov     %rdi, %rcx
    shr     $2, %rcx                # RCX = n >> 2 (number of full 4-element blocks)
    test    %rcx, %rcx
    jz      .Ltail                  # n in 1..3: scalar path only

.Lvec_loop:
    # YMM0 = a[i..i+3] (unaligned load, no alignment assumption)
    vmovdqu (%rsi), %ymm0

    # YMM1 = [x3, a0, a1, a2] (dest lane0 gets source lane3, blended away next)
    vpermq  $0x93, %ymm0, %ymm1             # [x3, x0, x1, x2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1     # YMM1 = [0, a0, a1, a2]

    # Level-1 in-block scan
    vpaddq  %ymm1, %ymm0, %ymm0             # [a0, a0+a1, a1+a2, a2+a3]

    # YMM2 = [0, 0, t1, t1] with t1 = a0+a1
    vpermq  $0x55, %ymm0, %ymm2             # broadcast qword lane 1: [t1,t1,t1,t1]
    vpblendd $0x03, %ymm3, %ymm2, %ymm2     # zero dwords 0,1 => qwords 0,1
                                            # YMM2 = [0, 0, t1, t1]

    # Level-2 in-block scan: full inclusive scan of the block
    vpaddq  %ymm2, %ymm0, %ymm0             # [p0, p1, p2, p3]

    # Add running carry from all previous blocks
    vpaddq  %ymm4, %ymm0, %ymm0

    # Store out[i..i+3] (unaligned, out not read first)
    vmovdqu %ymm0, (%rdx)

    # New carry = block total = lane 3 of YMM0 (= s + a0+a1+a2+a3)
    vpermq  $0xFF, %ymm0, %ymm1             # broadcast lane 3
    vmovq   %xmm1, %rax                     # RAX = carry (used by tail)
    vmovdqa %ymm1, %ymm4                    # YMM4 = broadcast carry

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Ltail:
    # R8 = n & 3 remaining elements (RAX already holds the scalar carry)
    mov     %rdi, %r8
    and     $3, %r8
    jz      .Ldone

.Ltail_loop:
    add     (%rsi), %rax            # s += a[i]
    mov     %rax, (%rdx)            # out[i] = s
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum
