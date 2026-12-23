# prefix_sum(long n, const long *a, long *out)  — AVX2/SSE2, SysV, GNU as AT&T
# void prefix_sum(long n, const long *a, long *out)
#   out[i] = a[0] + a[1] + ... + a[i]
#
# NOTE: the original plan had an error: a plain paddq of the running
# carry [s,s] onto [a[i],a[i+1]] yields lane-wise sums, NOT the within-pair
# prefix.  The pair must first be turned into its own prefix
# [a[i], a[i]+a[i+1]] before the carry is added.  That is fixed below by
# adding [0, a[i]] (built with vpunpcklqdq against a zero register) to the
# loaded pair before folding in the carry.

.text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # Args: n = RDI, a = RSI, out = RDX
    # Internal: RSI = src ptr (advancing), RDX = dst ptr (advancing),
    #           RCX = n >> 2 (block count), R9 = n & 3 (tail count),
    #           R8 = scalar carry, XMM2 = carry s broadcast to both lanes,
    #           XMM6 = zero (for building [0, a[i]]).

    # RCX = n >> 2  (number of full 4-element blocks)
    movq    %rdi, %rcx
    shrq    $2, %rcx

    # R9 = n & 3   (leftover element count)
    movl    %edi, %r9d
    andl    $3, %r9d

    # XMM2 = broadcast(s = 0); XMM6 = 0
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm6, %xmm6, %xmm6

    # ---------------- main loop: 4 elements per iteration ----------------
    testq   %rcx, %rcx
    jz      .Ltail
.Lmain:
    # YMM0 = a[i], a[i+1] | a[i+2], a[i+3] (unaligned 256-bit load)
    vmovupd (%rsi), %ymm0

    # XMM1 = high lane = a[i+2], a[i+3]
    vextracti128 $1, %ymm0, %xmm1

    # ---- low pair: [a[i], a[i+1]] -> [a[i], a[i]+a[i+1]] ----
    vpunpcklqdq %xmm0, %xmm6, %xmm4     # XMM4 = [0, a[i]]
    vpaddq  %xmm4, %xmm0, %xmm0         # XMM0 = [a[i], a[i]+a[i+1]]
    vpaddq  %xmm2, %xmm0, %xmm0         # += [s,s] -> [s+a[i], s+a[i]+a[i+1]]
                                        #       = out[i], out[i+1]
    vmovupd %xmm0, (%rdx)

    # XMM3 = broadcast(out[i+1]) = [s', s']  (duplicate high qword)
    vpunpckhqdq %xmm0, %xmm0, %xmm3

    # ---- high pair: [a[i+2], a[i+3]] -> [a[i+2], a[i+2]+a[i+3]] ----
    vpunpcklqdq %xmm1, %xmm6, %xmm4     # XMM4 = [0, a[i+2]]
    vpaddq  %xmm4, %xmm1, %xmm1         # XMM1 = [a[i+2], a[i+2]+a[i+3]]
    vpaddq  %xmm3, %xmm1, %xmm1         # += [s',s'] -> out[i+2], out[i+3]
    vmovupd %xmm1, 16(%rdx)

    # XMM2 = broadcast(out[i+3]) : new running sum for next iteration
    vpunpckhqdq %xmm1, %xmm1, %xmm2

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lmain

.Ltail:
    # R8 = scalar carry s (low qword of the broadcast; 0 if main loop skipped)
    movq    %xmm2, %r8

    # ---------------- scalar loop: remaining 0..3 elements ----------------
    testl   %r9d, %r9d
    jz      .Ldone
.Lscalar:
    movq    (%rsi), %rax
    addq    %rax, %r8
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %r9d
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
