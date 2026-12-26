# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n -> rdi, a -> rsi, out -> rdx
#
# Computes out[i] = a[0] + ... + a[i] for i = 0..n-1.
#
# Vectorized loop: processes 4 int64 values per iteration with AVX2.
#   Within a block [v0,v1,v2,v3]:
#     step 1: y = v + [0,v0,v1,v2]        -> [v0, v0+v1, v1+v2, v2+v3]
#     step 2: y = y + [0,0,y0,y1]         -> [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
#   which are the exact prefix sums of the block. A broadcast carry
#   (the last prefix of the previous block) is added before storing.
# Remainder (n % 4) is handled with a simple scalar loop.

    .text
    .p2align 4
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    vpxor   %ymm7, %ymm7, %ymm7            # constant zero vector (for blends)
    vpxor   %ymm4, %ymm4, %ymm4            # carry vector (broadcast of block total), starts 0

.Lvec_loop:
    cmp     $4, %rdi                       # any full 4-element block left?
    jl      .Ltail_prep

    vmovdqu (%rsi), %ymm0                  # v = [a0, a1, a2, a3]

    # --- step 1: y = v + [0, v0, v1, v2] ---
    vpermq  $0x24, %ymm0, %ymm1            # [v0, v1, v2, v0]
    vpblendd $0x01, %ymm7, %ymm1, %ymm1    # lane0 <- 0   => [0, v0, v1, v2]
    vpaddq  %ymm1, %ymm0, %ymm0            # y = [v0, v0+v1, v1+v2, v2+v3]

    # --- step 2: y = y + [0, 0, y0, y1] ---
    vpermq  $0x44, %ymm0, %ymm1            # [y0, y1, y0, y1]
    vpblendd $0x03, %ymm7, %ymm1, %ymm1    # lanes 0,1 <- 0 => [0, 0, y0, y1]
    vpaddq  %ymm1, %ymm0, %ymm0            # [s0, s0+s1, s0+s1+s2, s0+s1+s2+s3]

    # --- add carry from previous blocks ---
    vpaddq  %ymm4, %ymm0, %ymm0            # offset by running total of all earlier blocks
    vmovdqu %ymm0, (%rdx)                  # store block

    # --- update carry: broadcast last element of the block ---
    vpermq  $0xFF, %ymm0, %ymm4            # carry = broadcast(block_total)

    add     $32, %rsi                      # a   += 4
    add     $32, %rdx                      # out += 4
    sub     $4, %rdi                       # n   -= 4
    jmp     .Lvec_loop

.Ltail_prep:
    xor     %rax, %rax                     # s = 0
    test    %rdi, %rdi
    je      .Ldone

.Ltail_loop:
    add     (%rsi), %rax                   # s += a[i]
    mov     %rax, (%rdx)                   # out[i] = s
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
