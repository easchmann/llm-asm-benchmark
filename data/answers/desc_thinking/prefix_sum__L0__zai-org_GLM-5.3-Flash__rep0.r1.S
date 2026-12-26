#
# void prefix_sum(long n, const long *a, long *out)
#
# Computes out[i] = a[0] + ... + a[i] for i in [0, n).
#
# System V AMD64 args: rdi = n, rsi = a, rdx = out
#
# Strategy:
#   - rcx is the running element index; a and out are accessed relative to
#     their base pointers with (%rsi,%rcx,8) / (%rdx,%rcx,8) everywhere,
#     so the vector part and the scalar tail stay consistent.
#   - For n >= 4, process 4-element blocks with AVX2 using an intra-vector
#     prefix scan:
#         t  = (a0, a1, a2, a3)
#         u  = (0,  a0, a1, a2)
#         s  = t + u = (a0, a1+a0, a2+a1, a3+a2)          # pairwise
#         w  = (0, 0,  s0, s1)
#         p  = s + w = (s0, s1, s2+s0, s3+s1)             # full block prefix
#         p += broadcast(carry)                           # add running total
#     The last element of the block becomes the new carry, which is kept
#     both in rax (scalar sum, for the tail) and broadcast in ymm1.
#   - Remaining elements handled by a scalar loop starting from rax.
#

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    xorl  %eax, %eax                  # rax = running total = 0
    xorl  %ecx, %ecx                  # rcx = element index = 0
    cmpq  $4, %rdi
    jb    .Lscalar                    # no full block: scalar loop only

    movq  %rdi, %r9
    andq  $-4, %r9                    # r9 = number of elements covered by blocks

    vpxor  %xmm0, %xmm0, %xmm0        # ymm0 = zero (blend source)
    vpxor  %xmm1, %xmm1, %xmm1        # ymm1 = broadcast carry = 0

.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm2      # t = (a0, a1, a2, a3)

    # --- step 1: add the value from the previous lane ---
    vpermq  $0x90, %ymm2, %ymm3       # (a0, a0, a1, a2)
    vpblendd $0x03, %ymm0, %ymm3, %ymm3   # (0, a0, a1, a2)
    vpaddq  %ymm3, %ymm2, %ymm2       # s = (a0, a1+a0, a2+a1, a3+a2)

    # --- step 2: add the value from two lanes earlier ---
    vpermq  $0x40, %ymm2, %ymm3       # (s0, s0, s0, s1)
    vpblendd $0x0f, %ymm0, %ymm3, %ymm3   # (0, 0, s0, s1)
    vpaddq  %ymm3, %ymm2, %ymm2       # p = (s0, s1, s2+s0, s3+s1)

    # --- add the running carry into every lane ---
    vpaddq  %ymm1, %ymm2, %ymm2

    vmovdqu %ymm2, (%rdx,%rcx,8)      # store 4 outputs

    # --- new carry = last element of this block (in rax too) ---
    vextracti128 $1, %ymm2, %xmm2
    vpextrq $3, %xmm2, %rax
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm1

    addq  $4, %rcx
    cmpq  %r9, %rcx
    jb    .Lvloop

    vzeroupper                        # clear upper ymm bits (AVX/SSE transition)

.Lscalar:
    cmpq  %rdi, %rcx
    jae   .Ldone                      # no tail
    # rax already holds the sum of all processed elements
.Lsloop:
    addq  (%rsi,%rcx,8), %rax         # s += a[i]
    movq  %rax, (%rdx,%rcx,8)         # out[i] = s
    incq  %rcx
    cmpq  %rdi, %rcx
    jb    .Lsloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
