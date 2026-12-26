# void prefix_sum(long n, const long *a, long *out)
# Computes running prefix sums: out[i] = a[0] + a[1] + ... + a[i]
#
# GNU assembler, AT&T syntax, System V x86-64 ABI.
# Uses AVX (256-bit shift not needed; we process 4 quads per block with xmm ops
# using vpslldq zero-filling shifts, vpunpckhqdq for the running carry, and
# vpaddq for the sums).  AVX2 not required, but mixing is allowed.
#
# Register usage:
#   rdi = n -> tail count (n & 3)
#   rsi = const long *a
#   rdx = long *out
#   rcx = block loop counter (n >> 2)
#   rax = scalar running sum in the tail loop
#   xmm0 = first pair of the current 4-element block
#   xmm1 = second pair of the current 4-element block
#   xmm2 = scratch (zero-filled shifted vector)
#   xmm3 = carry, kept uniform (same value in both quadwords)
#
# Invariant entering each block iteration:
#   xmm3 = { c, c } where c = a[0] + ... + a[k-1] for all k elements
#          already processed.
# Per block [a0,a1,a2,a3] starting at A:
#   pair0 <- c + [a0, a0+a1]
#   pair1 <- c + [a2, a0+a1+a2+a3]
#   new carry c' = c + a0 + a1 + a2 + a3 (uniform)

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    /* rcx = n (block count source) */
    movq    %rdi, %rcx
    /* edi = n & 3  -> number of trailing elements handled scalar */
    andl    $3, %edi
    /* rcx = n >> 2 -> number of 4-element blocks */
    shrq    $2, %rcx

    /* carry = {0, 0}; with n >= 1 this is the correct initial carry */
    vpxor   %xmm3, %xmm3, %xmm3

    testq   %rcx, %rcx
    jz      .Lscalar

.Lvector_loop:
    /* ---- first pair: [c + a0, c + a0 + a1] ---- */
    vmovdqu     (%rsi), %xmm0           # [a0, a1]
    vpslldq     $8, %xmm0, %xmm2        # [0, a0]
    vpaddq      %xmm3, %xmm2, %xmm2     # [c, c + a0]
    vpaddq      %xmm2, %xmm0, %xmm0     # [c + a0, c + a0 + a1]

    /* ---- second pair: [c + a2, c + a0 + a1 + a2 + a3] ---- */
    vmovdqu     16(%rsi), %xmm1         # [a2, a3]
    vpslldq     $8, %xmm1, %xmm2        # [0, a2]
    vpaddq      %xmm3, %xmm2, %xmm2     # [c, c + a2]
    vpaddq      %xmm2, %xmm1, %xmm1     # [c + a2, c + a2 + a3]

    vpunpckhqdq %xmm0, %xmm0, %xmm3     # carry so far: [c+a0+a1, c+a0+a1]
    vpaddq      %xmm3, %xmm1, %xmm1     # [c + a2, c + a0+a1+a2+a3]

    vpunpckhqdq %xmm1, %xmm1, %xmm3     # new carry: uniform c + a0+a1+a2+a3

    vmovdqu     %xmm0, (%rdx)
    vmovdqu     %xmm1, 16(%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    decq        %rcx
    jnz         .Lvector_loop

.Lscalar:
    /* rax = carry (low quadword of xmm3, equal to c) */
    vmovq       %xmm3, %rax
    testq       %rdi, %rdi
    jz          .Ldone

.Lscalar_loop:
    movq        (%rsi), %rcx
    addq        %rcx, %rax
    movq        %rax, (%rdx)
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
