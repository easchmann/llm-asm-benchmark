# prefix_sum(long n, const long *a, long *out)  — AVX2/SSE2, SysV, GNU as AT&T
# void prefix_sum(long n, const long *a, long *out)
#   out[i] = a[0] + a[1] + ... + a[i]

.text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # Args: n = RDI, a = RSI, out = RDX
    # Internal: RSI = src ptr (advancing), RDX = dst ptr (advancing),
    #           RCX = n >> 2 (block count), R9 = n & 3 (tail count),
    #           R8 = scalar carry, XMM2 = carry s broadcast to both lanes.

    # RCX = n >> 2  (number of full 4-element blocks)
    movq    %rdi, %rcx
    shrq    $2, %rcx

    # R9 = n & 3   (leftover element count)
    movl    %edi, %r9d
    andl    $3, %r9d

    # XMM2 = broadcast(s = 0)
    vpxor   %xmm2, %xmm2, %xmm2

    # ---------------- main loop: 4 elements per iteration ----------------
    testq   %rcx, %rcx
    jz      .Ltail
.Lmain:
    # YMM0 = a[i], a[i+1] | a[i+2], a[i+3] (unaligned 256-bit load)
    vmovupd (%rsi), %ymm0

    # XMM1 = high lane = a[i+2], a[i+3]
    vextracti128 $1, %ymm0, %xmm1

    # XMM0 (low lane of YMM0) += [s,s]
    #   -> [s+a[i], s+a[i]+a[i+1]] = out[i], out[i+1]
    vpaddq  %xmm2, %xmm0, %xmm0

    vmovupd %xmm0, (%rdx)

    # XMM3 = broadcast(out[i+1])  (duplicate high qword of XMM0)
    vpunpckhqdq %xmm0, %xmm0, %xmm3

    # XMM1 += [s',s']  -> out[i+2], out[i+3]
    vpaddq  %xmm3, %xmm1, %xmm1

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
