# void prefix_sum(long n, const long *a, long *out)
# GNU assembler (GAS), AT&T syntax, x86-64 System V (Linux)
#
# Computes the running (inclusive) prefix sum of a[] into out[].
#
# Strategy:
#   * A scalar loop handles n < 4 and the remainder (n & 3) elements.
#   * The main part is processed 4 elements at a time with AVX2:
#       - an intra-block inclusive scan is done with two log-steps:
#           s1 = b + shift_right_by_1(b)      (lane 0 filled with 0)
#           s2 = s1 + shift_right_by_2(s1)    (lanes 0,1 filled with 0)
#         s2 is the full inclusive scan of the block.
#       - a running carry, broadcast into all 4 lanes, is added afterwards,
#         and the last lane of the result becomes the new carry.
#
# Register usage (all caller-saved in SysV ABI):
#   rdi = n, rsi = a, rdx = out
#   rax = scalar running carry, rcx = element index
#   r8  = number of elements covered by the vector loop (n & ~3)
#   r9  = scratch for scalar tail
#   ymm0 = broadcast running carry
#   ymm4 = all-zero vector for vpblendd fill
#   ymm1, ymm2 = scratch

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        # scalar carry = 0, index = 0
        xorl    %eax, %eax
        xorl    %ecx, %ecx

        # n < 4 -> go straight to the scalar loop
        cmpq    $4, %rdi
        jb      .Ltail

        vpxor   %ymm0, %ymm0, %ymm0     # broadcast carry = 0
        vpxor   %ymm4, %ymm4, %ymm4     # constant zero for blend fills

        movq    %rdi, %r8
        andq    $-4, %r8                # elements handled by vector loop

.Lvec_loop:
        # ---- step 1: s1 = b + [0,b0,b1,b2] ----
        vmovdqu (%rsi,%rcx,8), %ymm2            # b = [b0,b1,b2,b3]
        vpermq  $0x91, %ymm2, %ymm1             # [b1,b0,b1,b2]
        vpblendd $0x03, %ymm4, %ymm1, %ymm1     # [0,b0,b1,b2]
        vpaddq  %ymm1, %ymm2, %ymm2             # s1 = [b0, b0+b1, b1+b2, b2+b3]

        # ---- step 2: s2 = s1 + [0,0,s1_0,s1_1] ----
        vpermq  $0x40, %ymm2, %ymm1             # [s1_0, s1_0, s1_0, s1_1]
        vpblendd $0x0f, %ymm4, %ymm1, %ymm1     # [0,0,s1_0,s1_1]
        vpaddq  %ymm1, %ymm2, %ymm2             # inclusive scan of block

        # ---- add running carry and store ----
        vpaddq  %ymm0, %ymm2, %ymm2             # + broadcast carry
        vmovdqu %ymm2, (%rdx,%rcx,8)

        # update broadcast carry = last lane of result
        vpermq  $0xff, %ymm2, %ymm0

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvec_loop

        # extract the 64-bit carry (all 4 lanes of ymm0 are equal)
        vpextrq $1, %xmm0, %rax

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone

.Ltail_loop:
        movq    (%rsi,%rcx,8), %r9
        addq    %rax, %r9
        movq    %r9, (%rdx,%rcx,8)
        movq    %r9, %rax
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum
