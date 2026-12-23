# prefix_sum.S - x86-64 AVX2 implementation
# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64: %rdi = n, %rsi = a, %rdx = out
#
# Strategy: process 4 longs per iteration with AVX2.  Within each
# 256-bit block compute a local inclusive scan:
#   [a,b,c,d]
#     vpslldq/add          -> [a, a+b, c, c+d]
#     vperm2i128/vpunpckhqdq -> build [0,0, a+b, a+b]
#     add                  -> [a, a+b, a+b+c, a+b+c+d]
# then add the broadcast running total from previous blocks, store,
# and extract the new running total.  The n % 4 remainder is handled
# by a short scalar loop.  All counters/pointer arithmetic are
# 64-bit; only caller-saved registers are used (leaf function,
# no stack frame).

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = running total S broadcast in all lanes (0)

    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = number of full 4-element blocks
    movq    %rdi, %r8
    andq    $3, %r8                 # r8  = tail count (n mod 4)

    testq   %rcx, %rcx
    jz      .Ltail_setup            # fewer than 4 elements: skip vector loop

    .p2align 4
.Lvec_loop:
    # ymm0 = [a, b, c, d]  (current block)
    vmovdqu (%rsi), %ymm0

    # Local inclusive scan within the block:
    #   per-128-lane byte shift left by 8: [0, a, 0, c]
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0     # [a, a+b, c, c+d]

    #   move low half up, zeroing the low half: [0, 0, a, a+b]
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1
    #   duplicate the high qword of each lane: [0, 0, a+b, a+b]
    vpunpckhqdq %ymm1, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0     # [a, a+b, a+b+c, a+b+c+d]

    # Add carry from all previous blocks and store results.
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    # New running total = top lane, broadcast to all lanes.
    vpermq  $0xff, %ymm0, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Ltail_setup:
    vmovq   %xmm3, %rax             # rax = s (0 if vector loop never ran)
    testq   %r8, %r8
    jz      .Ldone
    movq    %r8, %rcx

.Ltail_loop:
    addq    (%rsi), %rax            # s += a[i]
    movq    %rax, (%rdx)            # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalties
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
