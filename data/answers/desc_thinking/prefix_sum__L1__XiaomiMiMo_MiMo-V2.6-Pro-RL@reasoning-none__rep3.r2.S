    .text
    .globl prefix_sum
    .type prefix_sum, @function

# ---------------------------------------------------------------------------
# register allocation
#   rdi = n (runtime arg)
#   rsi = a (input pointer)
#   rdx = out (output pointer)
#   rcx = remaining count in current loop
#   rax = running scalar sum s
#   xmm0 = broadcast of s across all 4 lanes <s,s,s,s>
#   xmm1 = loaded block <a0,a1,a2,a3>
#   xmm2 = block-local prefix (adds)
#   xmm3 = temp
#   r8, r9 / xmm4, xmm5 = temps for constructing rotations
# ---------------------------------------------------------------------------

prefix_sum:
    movq    %rdi, %rcx              # rcx = n
    xorq    %rax, %rax              # s = 0

    cmpq    $4, %rcx
    jl      .Lscalar_tail_entry

    # Broadcast s into every 64-bit lane of xmm0 using pshufd on movq result:
    #   after movq, xmm0 = <s, 0> as 2x64 (actually <s_low:hi, 0:0> dwords [s0,s1,0,0]).
    #   pshufd $0x44 selects dwords [0,1,0,1] -> lanes <s0,s1,s0,s1> = <s, s>.
    movq    %rax, %xmm0
    pshufd  $0x44, %xmm0, %xmm0     # <s, s>

    # Precompute shifts of zero for use as "shift" scratch
    xorpd   %xmm5, %xmm5

.Lavx_loop:
    # Load 4 elements
    movdqu  (%rsi), %xmm1           # <a0, a1, a2, a3>

    # Compute block-local prefix using SSE2 (no palignr). Approach:
    #   laneprefix[i] = sum_{j=0..i} a[j]
    #   We can do this as: step1 = X + pslldq(X,8)        -> <a0, a2? no...
    # Actually pslldq $8 shifts BYTES LEFT = towards HIGHER index:
    #   X = <a0,a1,a2,a3>;  pslldq(X, 8) = <0, 0, a0, a1>
    # So X + pslldq(X,8) = <a0, a1, a0+a2, a1+a3>  -- not what we want.
    #
    # SE2 shift right: psrldq(X, 8) = <a2, a3, 0, 0>
    # Also not directly useful.
    #
    # Correct SSE2 approach: use unpcklqdq / pshufd to construct shifts.
    #
    # We want elements rotated RIGHT by k elements (k=1,2,3):
    #   rot1 = <0, a0, a1, a2>
    #   rot2 = <0, 0, a0, a1>
    #   rot3 = <0, 0, 0, a0>
    # pshufd "$0x48"  selects dwords [0,1,2,2]? Let's use pshufd to reorder
    # 32-bit halves and then mask with byte-shuffle trades.
    #
    # Cheap trick: build rot1,rot2,rot3 using pslldq + slicing.
    #   pslldq $8, X  -> <0,0, a0, a1>   = 2-element rotate-right intent for lanes pointing at a0,a1
    #   (this is actually "rot by 2 elements to the right, filling zeros"):
    #   rot2 = pslldq(X, 8) = <0,0,a0,a1>.  (correct for rot2 concept.)
    #
    # For rot1 = <0, a0, a1, a2>: we can do pslldq $8 and then blend in a3 -> no.
    #   Alternative: rot1 = pslldq(X,8) rotated using pshufd to move lane 1 -> lane 0? not SSE2-friendly.
    # Simpler cost-effective method: fall back to SSE2 with unrolled scalar computations
    # merging into a vector store at the end via movq/pinsrq-esque (but SSE2 lacks pinsrq).
    # Store each lane separately then vector-load them is overkill too.
    #
    # Cleanest: do scalar lane-by-lane inside the block, and keep s in rax; don't overthink.

    # Inline-ish scalar within a 4-block? Just do straight scalar loop with
    # 4x unroll to help ILP — no fancy SIMD needed for prefix sum (truly serial).

    # a[i] load
    movq    (%rsi), %rax,... 
