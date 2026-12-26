# void prefix_sum(long n, const long *a, long *out)
#
# Computes a running prefix sum:
#     s = 0
#     for i in 0 .. n-1:
#         s += a[i]
#         out[i] = s
#
# Strategy (AVX2, chunks of 4 longs):
#   For a chunk x = [a0,a1,a2,a3] with incoming carry c:
#     1) t = x + srl(x,8)  (per-128-bit-lane byte shift by 8)
#          -> [a0, a0+a1, a2, a2+a3]
#     2) add [0, 0, a0+a1, a0+a1] (blend of zero vector with broadcast
#        of element 1 of t) -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
#     3) add the carry vector (broadcast of c) to all four elements
#          -> final prefix sums
#     4) new carry = broadcast of element 3 (vpermq)
#   A scalar tail handles the remaining n & 3 elements.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out  (System V ABI)

    # number of elements covered by full 4-element vectors: n & ~3
    mov     %rdi, %r8
    and     $-4, %r8
    lea     (%rsi,%r8,8), %r9       # %r9 = end of vectorized part of a

    vpxor   %xmm0, %xmm0, %xmm0     # %ymm0 = zero vector
    vmovdqa %ymm0, %ymm4            # %ymm4 = carry broadcast vector, initially 0

.Lvec_loop:
    cmp     %r9, %rsi
    jae     .Ltail

    vmovdqu (%rsi), %ymm1           # x = [a0,a1,a2,a3]
    vpsrldq $8, %ymm1, %ymm2        # per lane: [0, low quad]
    vpaddq  %ymm2, %ymm1, %ymm1     # [a0, s01, a2, s23]

    vpermq  $0x55, %ymm1, %ymm3     # broadcast s01 into all four quads
    vpblendd $0xF0, %ymm3, %ymm0, %ymm3   # [0, 0, s01, s01]
    vpaddq  %ymm3, %ymm1, %ymm1     # [a0, s01, s012, s0123]

    vpaddq  %ymm4, %ymm1, %ymm1     # add incoming carry to every element

    vpermq  $0xFF, %ymm1, %ymm4     # broadcast quad3 -> new carry vector
    vmovdqu %ymm1, (%rdx)           # store the four prefix sums

    add     $32, %rsi
    add     $32, %rdx
    jmp     .Lvec_loop

.Ltail:
    vzeroupper

    # running scalar sum continues from the vectorized carry
    vextracti128 $1, %ymm4, %xmm5
    vpextrq $1, %xmm5, %rax         # %rax = c (sum so far)

    # remaining element count: n & 3
    mov     %rdi, %rcx
    and     $3, %rcx

.Ltail_loop:
    test    %rcx, %rcx
    jz      .Ldone
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jmp     .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
