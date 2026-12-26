# void prefix_sum(long n, const long *a, long *out)
#
# Computes a running (inclusive) prefix sum of the array `a` into `out`.
#
# Strategy:
#   - A vectorized main loop processes 4 elements (one 256-bit vector) at a
#     time using AVX2.  Within each block, an inclusive prefix scan is built
#     with two hillis-steele style shift-and-add steps (implemented via
#     VPERMQ lane rotations + VPBLENDD masking).  A per-lane "carry" holding
#     the running total from all previous blocks is added to every lane, and
#     after the store the new carry is the broadcast of the last lane (the
#     block total).
#   - Remaining 0..3 elements are handled scalar-wise: out[i] = a[i] + carry,
#     since the carry already contains the sum of all preceding elements.
#
# AT&T syntax, System V AMD64 ABI, no calls, no AVX-512.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax                  # i = 0
    vpxor   %xmm4, %xmm4, %xmm4         # carry (broadcast) = 0
    lea     -3(%rdi), %rcx              # limit = n - 3 (vector loop bound)

.Lvec_loop:
    cmpq    %rcx, %rax                  # while (i < n - 3)
    jge     .Ltail

    vmovdqu (%rsi,%rax,8), %ymm0        # ymm0 = a[i..i+3]
    vmovdqa %ymm0, %ymm3                # copy for blend (original block)

    # --- hillis-steele step 1: lane i += lane i-1 ---
    vpermq  $0x93, %ymm0, %ymm1         # shift lanes by +1 (lane1<-lane0, ...)
    vpaddq  %ymm1, %ymm0, %ymm0         # partial scan (lane0 garbage)
    vpblendd $0x03, %ymm3, %ymm0, %ymm0 # restore correct lane0 (= a[i])
    vmovdqa %ymm0, %ymm3                # copy for next blend

    # --- hillis-steele step 2: lane i += lane i-2 ---
    vpermq  $0x4F, %ymm0, %ymm1         # shift lanes by +2
    vpaddq  %ymm1, %ymm0, %ymm0         # complete in-block scan (lanes 0,1 stale)
    vpblendd $0x0F, %ymm3, %ymm0, %ymm0 # restore correct lanes 0,1

    vpaddq  %ymm4, %ymm0, %ymm0         # add carry from previous blocks
    vmovdqu %ymm0, (%rdx,%rax,8)        # store out[i..i+3]
    vpermq  $0xFF, %ymm0, %ymm4         # carry = broadcast of new total (lane3)

    addq    $4, %rax
    jmp     .Lvec_loop

.Ltail:
    # carry scalar (lane0 of the broadcast carry register)
    vextracti128 $0, %ymm4, %xmm0
    vmovq   %xmm0, %r9                  # r9 = sum of all elements before i

.Ltail_loop:
    cmpq    %rdi, %rax                  # while (i < n)
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8          # r8 = a[i]
    addq    %r9, %r8                    # r8 += carry
    movq    %r8, (%rdx,%rax,8)          # out[i] = r8
    movq    %r8, %r9                    # carry = out[i] (running total)
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum
