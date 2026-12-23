# prefix_sum(long n, const long *a, long *out)
# System V ABI: %rdi = n, %rsi = a, %rdx = out
# Computes out[i] = a[0] + a[1] + ... + a[i]  for 0 <= i < n.
# AVX2: blocks of 4 int64 lanes are scanned with a Kogge-Stone style
# permutation/add network; %r8 holds the running carry (total of all
# previous blocks); a scalar loop handles the last n & 3 elements.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        # %rdi = n (>= 1), %rsi = a, %rdx = out
        vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = zero (for blends)
        xorl    %r8d, %r8d              # r8 = carry = 0
        movq    %rdi, %rcx              # rcx = n
        andl    $3, %edi                # rdi = n & 3  (tail element count)
        shrq    $2, %rcx                # rcx = n >> 2 (full 4-lane blocks)
        je      .Ltail                  # no full blocks -> scalar only

.Lvec_loop:
        # load block [a4k .. a4k+3]
        vmovdqu (%rsi), %ymm0

        # --- local scan step 1: shift by one lane ---
        # ymm1 = (a0, a0, a1, a2)
        vpermq  $0x90, %ymm0, %ymm1
        # zero lane 0: ymm1 = (0, a0, a1, a2)
        vpblendd $0x01, %ymm3, %ymm1, %ymm1
        # ymm0 = (a0, a0+a1, a1+a2, a2+a3)
        vpaddq  %ymm1, %ymm0, %ymm0

        # --- local scan step 2: shift by two lanes ---
        # ymm1 = (a0, a0, a0, a0+a1)
        vpermq  $0x40, %ymm0, %ymm1
        # zero lanes 0-1: ymm1 = (0, 0, a0, a0+a1)
        vpblendd $0x03, %ymm3, %ymm1, %ymm1
        # ymm0 = full inclusive 4-lane scan
        vpaddq  %ymm1, %ymm0, %ymm0

        # --- inject running carry from previous blocks ---
        vmovq   %r8, %xmm1
        vpbroadcastq %xmm1, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        # store out[4k .. 4k+3]
        vmovdqu %ymm0, (%rdx)

        # --- update carry with lane 3 of the block result ---
        vextracti128 $1, %ymm0, %xmm2
        vpextrq $1, %xmm2, %r8

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lvec_loop

.Ltail:
        # handle remaining 0..3 elements with the scalar carry
        testl   %edi, %edi
        je      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        addq    %r8, %rax
        movq    %rax, (%rdx)
        movq    %rax, %r8
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
