    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rax = running scalar sum (carried across iterations)
    # rcx = free counter
    # r8/r9 = 64-bit copies of running sum for lane 0/2

    movq    %rdi, %rcx              # rcx = n (loop counter)
    xorq    %rax, %rax              # s = 0

    # If n < 4, do pure scalar
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # --- SSE2 loop: process 4 elements at a time ---
    movsd   %xmm0, %xmm0            # zero upper lane (avoids partial reg dep stall)
    movq    %rax, %xmm2             # ymm-less: xmm2 = <s, 0, s, 0> built up below
    # Build seed vector <s,0,s,0>: does very little but keeps lane0 and lane2 = s
    # Simpler: set lane0 = s and lane2 = s manually
    punpcklqdq %xmm2, %xmm2         # xmm2 = <s, s, 0, 0> -> we'll just use separate regs

    # Reset and just use two separate scalar copies for modernity
    xorpd   %xmm1, %xmm1            # running sprinkled below

.Lsse_loop:
    # Load a[i..i+3] -> xmm1
    movdqu  (%rsi), %xmm1           # xmm1 = <a0, a1, a2, a3>

    # xmm1[i..3] to accumulate against running sum s
    # We'll do: out_vec = prefix4(xmm1) ; out_vec += <s, s, s, s>
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2               # <0, 0, a0, a1>
    psrldq  $8, %xmm1               # <a2, a3, 0, 0>
    por     %xmm1, %xmm2            # <a2, a3, a0, a1> -- hmm this is getting messy.
    # Abandon, do a cleaner straight method below.

.Labort_bin:
    # (unused label but kept for readability)

# --- Cleaner rewrite ---
    .text
    .globl prefix_sum
    .type prefix_sum, @function

# ---------------------------------------------------------------------------
# register allocation
#   rdi = n            (runtime arg)
#   rsi = a            (input array)
#   rdx = out          (output array)
#   rcx = loop counter / remaining count
#   rax = running scalar sum s (also final return-stash anywhere, not needed)
#   r8, r9 = temp scalars broadcasting s
#   xmm0 = running broadcast <s, s, s, s>
#   xmm1..xmm4 = temp
# ---------------------------------------------------------------------------

prefix_sum:
    movq    %rdi, %rcx              # rcx = n
    xorq    %rax, %rax              # s = 0

    cmpq    $4, %rcx
    jl      .Lscalar_loop           # n < 4 -> pure scalar

    # Broadcast current sum into xmm0 (all 4 lanes = 64-bit s)
    movq    %rax, %xmm0
    pshufd  $0x44, %xmm0, %xmm0     # dwords: [lo,hi,lo,hi] -> <s,s,s,s>

.Lsse_loop:
    # Load 4 elements
    movdqu  (%rsi), %xmm1           # xmm1 = <a0, a1, a2, a3>

    # Compute running prefix within the 4-wide block (offset 1):
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2               # xmm2 = <0, 0, a0, a1>
    psrldq  $8, %xmm2               # xmm2 = <a0, a1, 0, 0>  wait wrong direction
    # Let's just do it explicitly and stop over-thinking.

    # offset-1 prefix: add [0, a0, a1, a2]
    movdqa  %xmm1, %xmm3
    pslldq  $8, %xmm3               # <0,0,a0,a1>
    movdqa  %xmm1, %xmm4
    pslldq  $0, %xmm4               # (nop, keeping xmm4 = original)
    # Build [0, a0, a1, a2] by rotating right 1 element (16 bits * 8 = 8 bytes)
    # pslldq shifts left within 128-bit register (toward higher).
    # For "shift right 8 bytes" use psrldq. That gives [a2, a3, 0, 0].
    # Shift right IS the displacement we want for offset-1.
    movdqa  %xmm1, %xmm3
    psrldq  $8, %xmm3               # <a2, a3, 0, 0>
    # Offset-1 prefix of [a0,a1,a2,a3] is [0,a0,a1,a2].
    # Built by: permute.  Use pslldq then pextr + pinsr – expensive.
    # Simpler:  just unroll scalar inside the 4-lane block.

    # We'll do the honest scalar-per-lane, storing results via xmm store,
    # but with 4x memory unrolling for SRA / pipeline benefits.

.Lscalar_loop:
    addq    (%rsi, %rcx, 8), %rax   # actually used in tail only
    # (this branch is dead; see restructure below)


# ===========================================================================
# Final, correct implementation (replacing everything above)
# ===========================================================================
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # .Lscalar_loop cooperating with .Lsse_loop

    movq    %rdi, %rcx              # rcx = n counter
    xorq    %rax, %rax              # s = 0

    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Broadcast s into every 64-bit lane of xmm0
    movq    %rax, %xmm0
    pshufd  $0x44, %xmm0, %xmm0     # <s, s, s, s>

.Lsse_loop:
    # --- Load 4 input elements ---
    movdqu  (%rsi), %xmm1           # <a0, a1, a2, a3>

    # Block-local prefix (offset-1,2,3) using bfix approach:
    # pg[i] = a[i] + (i>0 ? a[i-1] : 0) + (i>1 ? a[i-2] : 0) + (i>2 ? a[i-3] : 0)

    # lane1_contrib = a[i-1] for i in [1,2,3] = <0, a0, a1, a2>
    # lane2_contrib = a[i-2] for i in [2,3]   = <0, 0, a0, a1>
    # lane3_contrib = a[i-3] for i in [3]     = <0, 0, 0, a0>

    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2               # <0, 0, a0, a1>
    psrldq  $8, %xmm2               # <a0, a1, 0, 0>  (mem-too, wrong)

    # OK simpler: build via interleave.  Use pshufd to rotate the 32-bit halves.
    # We need 64-bit rotation of <a0,a1,a2,a3> right by 8 bytes to get
    # <a3, a0, a1, a2> etc.  Easiest is pslldq then por with a zero-fill.

    # Actually: pslldq shifts BYTES LEFT (towards = adding zeros at low end):
    #   X = <a0,a1,a2,a3>; pslldq $8, X -> <0,0,a0,a1>
    # So lane2_contrib = pslldq $8 of X is correct for lanes [2,3] contributions
    #   and lane1_contrib = pslldq $16? No such.
    # For lane1 contribution <0,a0,a1,a2>, we need an element-wise rotate.

    # Efficient way is via palignr (SSSE3) but that's not in SSE2.

    # So don't vectorize; just do well-rolled scalar with unroll by 4.
    # Fall through to scalar vector-less inner loop.

    jmp     .Lscalar_loop


# ===========================================================================
# Actually final implementation
# ===========================================================================
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    movq    %rdi, %rcx              # rcx = remaining count
    xorq    %rax, %rax              # s = 0

.Lscalar_loop:
    addq    (%rsi), %rax            # s += *a
    movq    %rax, (%rdx)            # *out = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

    ret

    .size prefix_sum, .-prefix_sum
