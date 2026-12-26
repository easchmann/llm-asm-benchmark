# prefix_sum(long n, const long *a, long *out)  --  System V AMD64 ABI
#   rdi = n, rsi = a, rdx = out
#
# Vectorized inclusive scan: 4 elements (k = 4 x 64-bit lanes) per iteration.
#   y   = x + (x << 64)   within each 128-bit lane  -> [x0, x0+x1, x2, x2+x3]
#   add (x0+x1) to the upper lane, add broadcast carry from the previous block
#   carry for the next block = lane 3 of the result
# Tail (n % 4 elements) handled with scalar instructions.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        xorq    %rcx, %rcx              # i = 0
        xorq    %r9,  %r9               # scalar running sum (used by tail)

        cmpq    $4, %rdi
        jl      .Ltail                  # n < 4: nothing vectorized

        movq    %rdi, %r8
        andq    $-4, %r8                # r8 = n & ~3  (first index not handled)

        vpxor   %ymm0, %ymm0, %ymm0     # carry (all 4 lanes) = 0

        .p2align 4
.Lloop:
        vmovdqu (%rsi,%rcx,8), %ymm1            # x = a[i..i+3]
        vpslldq $8, %ymm1, %ymm2                # [0, x0, 0, x2]
        vpaddq  %ymm2, %ymm1, %ymm1             # [x0, x0+x1, x2, x2+x3]
        vpermq  $0x55, %ymm1, %ymm2             # broadcast (x0+x1) = lane1
        vperm2i128 $0x08, %ymm2, %ymm2, %ymm2   # [0, 0, x0+x1, x0+x1]
        vpaddq  %ymm0, %ymm2, %ymm2             # fold in carry of previous block
        vpaddq  %ymm2, %ymm1, %ymm1             # inclusive scan of the 4 lanes
        vmovdqu %ymm1, (%rdx,%rcx,8)            # out[i..i+3]
        vpermq  $0xFF, %ymm1, %ymm0             # carry = s[i+3] (all lanes)
        addq    $4, %rcx
        cmpq    %r8, %rcx
        jl      .Lloop

        vmovq   %xmm0, %r9              # scalar carry for the tail

.Ltail:
        cmpq    %rdi, %rcx
        jge     .Ldone
.Ltail_loop:
        movq    (%rsi,%rcx,8), %r8
        addq    %r8, %r9
        movq    %r9, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
