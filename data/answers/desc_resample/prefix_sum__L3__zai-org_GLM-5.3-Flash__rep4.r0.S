# prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Computes out[i] = a[0] + a[1] + ... + a[i]   (inclusive prefix sum)
#
# Strategy: process 4 qwords (one AVX2 ymm) at a time.
#   1) scan the 4 elements in-block,
#   2) add the running carry (total of all previous blocks) to all lanes,
#   3) the last lane becomes the new carry.
# A scalar loop handles the tail (n mod 4 elements).

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16
prefix_sum:
    # r8 = number of elements handled vectorized = n & ~3
    movq    %rdi, %r8
    andq    $-4, %r8
    leaq    (%rsi,%r8,8), %r9        # end of vectorized part of a
    leaq    (%rdx,%r8,8), %r10       # end of vectorized part of out
    vpxor   %xmm4, %xmm4, %xmm4      # ymm4 = carry broadcast = 0
    xorl    %eax, %eax               # scalar running carry = 0
    testq   %r8, %r8
    jz      .Ltail

.Lvec_loop:
    vmovdqu (%rsi), %ymm0            # v = [a0, a1, a2, a3]

    # in-block scan:
    # shift each 128-bit lane right by 8 bytes:  t = [0, a0, 0, a2]
    vpsrldq $8, %ymm0, %ymm1
    vpaddq  %ymm0, %ymm1, %ymm1      # y = [a0, a0+a1, a2, a2+a3]
    vpermq  $0x55, %ymm1, %ymm2      # broadcast lane 1 (a0+a1) to all lanes
    vpaddq  %ymm1, %ymm2, %ymm2      # [2*a0, 2*(a0+a1), a0+a1+a2, a0+..+a3]
    vpblendd $0xF0, %ymm2, %ymm1, %ymm0
                                     # low 2 qwords from ymm1, high 2 from ymm2
                                     # -> [a0, a0+a1, a0+a1+a2, a0+..+a3]

    vpaddq  %ymm4, %ymm0, %ymm0      # add carry from previous blocks
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    vpermq  $0xFF, %ymm0, %ymm4      # carry = broadcast of last lane
    cmpq    %r9, %rsi
    jb      .Lvec_loop

    # extract final carry into rax for the scalar tail
    vextracti128 $0, %ymm4, %xmm0
    movq    %xmm0, %rax

.Ltail:
    subq    %r8, %rdi                # number of leftover elements (n mod 4)
    testq   %rdi, %rdi
    je      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax             # carry += a[i]
    movq    %rax, (%rdx)             # out[i] = carry
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
