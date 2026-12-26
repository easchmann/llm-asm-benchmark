# prefix_sum(long n, const long *a, long *out)
# out_i = a_0 + a_1 + ... + a_i
#
# System V AMD64: rdi = n, rsi = a, rdx = out
#
# Strategy:
#   - Process 4 elements at a time with AVX2:
#       1. Compute the inclusive prefix sum of the 4 loaded elements
#          in-register using two log2(4) shift-and-add steps
#          (vpermq + vpaddq, with vpblendd to zero the lanes that
#          would otherwise receive out-of-range shifted data).
#       2. Add a broadcast carry (running total of all previous blocks).
#       3. Store, then broadcast the last stored element as the new carry.
#   - Handle the (0..3) remaining elements with a scalar loop, carrying
#     the running total in a GPR (seeded from out[i-1], which is always
#     valid because the vector loop ran at least once on this path).
#   - n < 4 is handled entirely by a scalar loop.
#
# Only caller-saved registers are clobbered (rax, rcx, r8-r10, ymm0-ymm6).

    .text
    .globl  prefix_sum
    .p2align 4

prefix_sum:
    movq    %rdi, %r9               # r9 = n
    cmpq    $4, %r9
    jb      .Lscalar                # n < 4 : purely scalar

    xorl    %r8d, %r8d              # r8 = i (element index)
    vpxor   %xmm4, %xmm4, %xmm4     # ymm4 = carry offset, starts at 0
    vpxor   %xmm6, %xmm6, %xmm6     # ymm6 = zero (for blends)
    leaq    -3(%r9), %r10           # r10 = n-3 : last valid block start

.Lblock:
    cmpq    %r10, %r8
    jae     .Ltail                  # fewer than 4 elements left

    # Load 4 int64: [a_i, a_i+1, a_i+2, a_i+3]
    vmovdqu (%rsi,%r8,8), %ymm0

    # --- in-register inclusive prefix sum over the 4 lanes ---
    # step 1: t = [v0, v0, v1, v2], zero lane0, v += t
    vpermq  $0xB0, %ymm0, %ymm1     # [v0, v0, v1, v2]
    vpblendd $0x01, %ymm6, %ymm1, %ymm1   # [0, v0, v1, v2]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, a1+a2, a2+a3]

    # step 2: t = [v0, v0, v0, v1], zero lanes 0-1, v += t
    vpermq  $0x40, %ymm0, %ymm1     # [v0, v0, v0, v1]
    vpblendd $0x03, %ymm6, %ymm1, %ymm1   # [0, 0, v0, v1]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # --- add carry from previous blocks ---
    vpaddq  %ymm4, %ymm0, %ymm0

    # store result block
    vmovdqu %ymm0, (%rdx,%r8,8)

    # new carry = running total so far = last stored element, broadcast
    vbroadcastsd 24(%rdx,%r8,8), %ymm4

    addq    $4, %r8
    jmp     .Lblock

.Ltail:
    cmpq    %r9, %r8
    jae     .Ldone

    # carry = out[i-1]  (i >= 4 here, always valid)
    movq    -8(%rdx,%r8,8), %rcx
.Ltail_loop:
    addq    (%rsi,%r8,8), %rcx
    movq    %rcx, (%rdx,%r8,8)
    incq    %r8
    cmpq    %r9, %r8
    jb      .Ltail_loop
    jmp     .Ldone

.Lscalar:
    # n >= 1 guaranteed: out[0] = a[0]
    movq    (%rsi), %rcx
    movq    %rcx, (%rdx)
    movl    $1, %r8d
.Lscalar_loop:
    cmpq    %r9, %r8
    jae     .Ldone
    addq    (%rsi,%r8,8), %rcx
    movq    %rcx, (%rdx,%r8,8)
    incq    %r8
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum
