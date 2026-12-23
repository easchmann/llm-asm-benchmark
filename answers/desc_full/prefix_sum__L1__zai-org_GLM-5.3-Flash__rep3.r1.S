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
#     1) per-128-bit-lane pair sums after shifting right by 8 bytes:
#          x += vpsrldq(x, 8)  ->  [a0, a0+a1, a2, a2+a3]
#     2) add [0, 0, c, c] (blend of zero vector with broadcast carry):
#          -> [a0, a0+a1, a2+c, a2+a3+c]   (the prefix sums)
#     3) new carry = broadcast of element 3 (vpermq)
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
    vmovdqa %ymm0, %ymm4            # %ymm4 = carry broadcast, initially 0

.Lvec_loop:
    cmp     %r9, %rsi
    jae     .Ltail

    vmovdqu (%rsi), %ymm1           # x = [a0,a1,a2,a3]
    vpsrldq $8, %ymm1, %ymm2        # per lane: [0, low quad]
    vpaddq  %ymm2, %ymm1, %ymm1     # [a0, a0+a1, a2, a2+a3]

    # addend = [0, 0, c, c] from zero vector %ymm0 and broadcast carry %ymm4
    vpblendd $0xF0, %ymm4, %ymm0, %ymm3
    vpaddq  %ymm3, %ymm1, %ymm1     # [a0, a0+a1, a2+c, a2+a3+c]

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
```
