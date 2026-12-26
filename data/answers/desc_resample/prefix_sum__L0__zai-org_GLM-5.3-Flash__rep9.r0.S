# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Vectorized inclusive prefix sum using AVX2:
#   - block prefix: Hillis-Steele style two-pass scan over each 4-element block
#   - carry between blocks kept in a scalar register and broadcast-blocked-in

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xor     eax, eax                 # scalar carry s = 0 (zeroes full rax)
    mov     rcx, rdi
    shr     rcx, 2                   # number of full 4-element blocks
    vpxor   xmm3, xmm3, xmm3         # ymm3 = zero vector

    test    rcx, rcx
    jz      .Ltail

.Lvec:
    vmovdqu ymm2, [rsi]              # [a0, a1, a2, a3]

    # ---- pass 1: shift right by one qword and add ----
    vpermq  ymm4, ymm2, 0x90         # [a0, a0, a1, a2]
    vpblendd ymm4, ymm4, ymm3, 0x03  # [0,  a0, a1, a2]  (zero low qword)
    vpaddq  ymm5, ymm2, ymm4         # v1 = [a0, a0+a1, a1+a2, a2+a3]

    # ---- pass 2: shift right by two qwords and add ----
    vpermq  ymm4, ymm5, 0x40         # [v1_0, v1_0, v1_0, v1_1]
    vpblendd ymm4, ymm4, ymm3, 0x0F  # [0, 0, v1_0, v1_1]
    vpaddq  ymm5, ymm5, ymm4         # v2 = full block prefix [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # ---- add carry from previous blocks ----
    vmovq   xmm8, rax                # carry into xmm
    vpbroadcastq ymm6, xmm8          # broadcast carry
    vpaddq  ymm6, ymm5, ymm6         # final values for this block

    vmovdqu [rdx], ymm6              # store block

    # new carry = last element of the block
    vextracti128 xmm7, ymm6, 1       # high lane
    vpextrq rax, xmm7, 1             # carry = out[3 of block]

    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvec

.Ltail:
    mov     r9, rdi
    and     r9, 3                    # remaining elements (n & 3)
    jz      .Ldone
.Lscalar:
    mov     r10, [rsi]
    add     rax, r10                 # s += a[i]
    mov     [rdx], rax               # out[i] = s
    add     rsi, 8
    add     rdx, 8
    dec     r9
    jnz     .Lscalar

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
