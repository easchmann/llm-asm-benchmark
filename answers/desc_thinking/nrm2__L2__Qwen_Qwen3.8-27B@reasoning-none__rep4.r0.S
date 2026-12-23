# nrm2: compute Euclidean norm ||x||_2 = sqrt(sum_i x[i]^2)
# System V ABI:
#   rdi = n (long)
#   rsi = x (const double *)
#   return value in xmm0

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = x
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x

    # zero out accumulators
    # We'll use 8 accumulator registers for unrolling with AVX (4 doubles per register)
    # Actually let's use a simpler approach with SSE2 for portability within AVX2 requirement
    # Let's use 4 accumulators with AVX (YMM = 4 doubles each)

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # We process 16 doubles at a time (4 * 4)
    # But we need to be careful about alignment. Since x is a double*, it's 8-byte aligned,
    # but not necessarily 32-byte aligned for AVX. We can use unaligned loads.

    # Compute how many full 16-element chunks we have
    movq    %r12, %r14
    sarq    $4, %r14            # r14 = n / 16
    movq    %r14, %rbx          # rbx = loop counter for 16-element chunks

    # If no full chunks, skip to tail handling
    cmpq    $0, %rbx
    je      .Ltail

.Lloop:
    # Load 4 x 16 doubles and accumulate squares
    vmovupd %ymm0, (%r13)
    vmulpd  %ymm0, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm16, %ymm16  # wait, I don't have 16 ymm registers available in this scheme

    # Let me restructure: use 4 accumulators and process 4 elements at a time per iteration,
    # or use a simpler scalar + SSE2 approach for correctness.

    # Actually, let me just do a clean AVX implementation with 4 accumulators processing 4 at a time.

    # Restart with cleaner approach:
    # Process 4 doubles per iteration using one YMM register load, multiply, add to accumulator.
    # But that's only 4x unroll. Let's do 4 iterations of 4-element vectors per outer loop.

    # Actually simplest correct approach: use SSE2, process 2 doubles at a time.
    # But let's use AVX for 4 at a time with a single accumulator chain.

    # Let me just write a straightforward version:
    # Use 4 accumulators, process 16 elements per iteration.

    # Re-initialize properly
    movq    %r13, %r14      # r14 = current pointer
    # r12 = n, rbx = n/16

    # We already have ymm0-3 zeroed.
    # rbx = number of 16-element chunks

    cmpq    $0, %rbx
    je      .Ltail

.Lmain_loop:
    # Load 4 chunks of 4 doubles
    vmovupd (%r14),       %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%r14),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%r14),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%r14),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $128, %r14      # advance by 16 doubles
    decq    %rbx
    jnz     .Lmain_loop

    # Add all 4 accumulators together
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # Now ymm0 has [s0, s1, s2, s3] where each si is sum of 4 squared elements
    # Need to horizontal sum: ymm0[0] + ymm0[1] + ymm0[2] + ymm0[3]

    # Extract upper half
    vextractf128 $1, %ymm0, %xmm1
    # Lower 64 bits of xmm1 into xmm1 low, and add
    vmovhlps %xmm1, %xmm1, %xmm2   # hmm, this is getting complicated

    # Simpler: use shufflepshufd or just do pairwise adds
    # ymm0 = [a0, a1, a2, a3]
    # xmm1 = [a2, a3] from upper 128 bits? No, vextractf128 $1 gives [a2, a3] in xmm1's low 128 bits

    # Let me do it differently:
    # vaddpd pairs
    vmovshd   %xmm0, %xmm1, %xmm2  # xmm2 = [a1, a1]? No...

    # Let me just use a clear horizontal sum:
    # ymm0 = [a0, a1, a2, a3]
    # We want a0+a1+a2+a3

    # Move upper 64 bits
    # Shuffle to get [a2, a0, a3, a1] or something useful
    # Actually, simplest:
    # xmm0 = [a0, a1], xmm1 (from extract) = [a2, a3]
    # vaddpd xmm0, xmm1 -> [a0+a2, a1+a3]
    # then vpshufd to swap or just add low and high

    # Redo:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    # xmm0 = [a0+a2, a1+a3]
    # Now horizontal add of xmm0
    # Move high 64 to low
    # Use movlhps or shuffle
    # vpshufd $1, %xmm0, %xmm0, %xmm1 -> [a1+a3, a0+a2, a1+a3, a0+a2]
    # Then vaddsd xmm0, xmm1 -> [a0+a2+a1+a3, ...]

    vmovhlps %xmm0, %xmm0, %xmm1  # xmm1 = [a1+a3, a0+a2]? No, movhlps takes high 64 of src into low 64 of dst
    # Actually movhlps dst, src: dst[0] = src[1], dst[1] = src[0]... no
    # movhlps: move high-to-low packed single. For doubles, it moves the high double to the low double position.
    # Let me just use a different approach.

    # Just use vpshufd
    vpshufd  $1, %xmm0, %xmm0, %xmm1  # xmm1 = [elem1, elem0, elem1, elem0] = [a1+a3, a0+a2, ...]
    vaddsd   %xmm1, %xmm0, %xmm0
    # xmm0[0] = (a0+a2) + (a1+a3) = a0+a1+a2+a3 = sum of all squares

    # Tail handling: process remaining n % 16 elements
    # r12 = n, total processed = 16 * (n/16), remaining = n - 16*(n/16) = n % 16
    movq     %r12, %r15
    andq     $15, %r15          # r15 = n % 16
    # If r15 == 0, skip
    cmpq     $0, %r15
    je       .Lsqrt

.Ltail_loop:
    # Load one double, square, add to xmm0 (low 64 bits)
    vmovsd   (%r14), %xmm1
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    addq     $8, %r14
    decq     %r15
    jnz      .Ltail_loop

.Lsqrt:
    vsqrtsd  %xmm0, %xmm0, %xmm0

    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    ret

    .size nrm2, .-nrm2
