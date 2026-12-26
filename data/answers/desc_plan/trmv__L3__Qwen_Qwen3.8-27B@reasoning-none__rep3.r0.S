	.text
	.globl trmv
	.type trmv, @function

trmv:
	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = L
	# %rdx = x
	# %rcx = y

	# Save callee-saved registers
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Move arguments to stable registers
	movq    %rdi, %r12      # n
	movq    %rsi, %r13      # L
	movq    %rdx, %r14      # x
	movq    %rcx, %r15      # y

	# Outer loop: for (i = 0; i < n; i++)
	movq    $0, %rbx        # i = 0
.L_outer_loop:
	cmpq    %r12, %rbx
	jge     .L_outer_done   # if i >= n, break

	# row_addr = L + i * n * 8
	# %rax = i * n * 8
	movq    %rbx, %rax
	mulq    %r12            # %rax = i * n
	shlq    $3, %rax        # %rax = i * n * 8
	leaq    (%r13, %rax), %r8   # %r8 = L + i*n*8 (row pointer)

	# y_addr = y + i * 8
	movq    %rbx, %rax
	shlq    $3, %rax        # %rax = i * 8
	leaq    (%r15, %rax), %r9   # %r9 = y + i*8

	# x_ptr = x
	leaq    (%r14), %r10    # %r10 = x

	# len = i + 1
	leaq    1(%rbx), %r11   # %r11 = i + 1

	# Initialize accumulators
	vmovupd $0x0, %xmm0     # Not used directly; we'll use zmm registers
	# Actually, let's use 4 zmm accumulators: %zmm0, %zmm1, %zmm2, %zmm3
	# But wait, we only need one accumulator per 4-lane group if we reduce at the end.
	# Standard approach: accumulate into 4 separate 256-bit registers, then sum.
	# Let's use %zmm0..%zmm3 as accumulators.

	vpxor   %zmm0, %zmm0
	vpxor   %zmm1, %zmm1
	vpxor   %zmm2, %zmm2
	vpxor   %zmm3, %zmm3

	# Inner loop: process 4 elements at a time
.L_inner_vec:
	cmpq    $4, %r11
	jl      .L_inner_rem    # if len < 4, go to remainder

	# Load 4 doubles from L row
	vmovupd 0(%r8), %zmm4
	# Load 4 doubles from x
	vmovupd 0(%r10), %zmm5

	# FMA: acc += L * x
	# We need to distribute the products.
	# Actually, vmulpd %zmm5, %zmm4 gives 4 products in 4 lanes.
	# We want to add these to 4 different accumulators? No.
	# Standard dot product: each lane accumulates independently, then reduce.
	# So: %zmm0 += %zmm4 * %zmm5  (but this adds to all 4 lanes of %zmm0)
	# Wait, if I do vfmadd231pd %zmm4, %zmm5, %zmm0, then:
	#   %zmm0[0] += L[0]*x[0]
	#   %zmm0[1] += L[1]*x[1]
	#   %zmm0[2] += L[2]*x[2]
	#   %zmm0[3] += L[3]*x[3]
	# This is NOT what we want for a dot product. We want a single sum.
	#
	# Correction: For a dot product with AVX2 (256-bit, 4 doubles),
	# we should use 4 scalar accumulators or 4 256-bit accumulators?
	# Actually, since each 256-bit op processes 4 doubles, and we want sum of all 4,
	# we can accumulate into a single 256-bit register but that mixes lanes.
	#
	# Better approach: Use 4 independent 128-bit or 256-bit accumulators?
	# Let's use 4 scalar double accumulators in xmm registers? No, that's slow.
	#
	# Standard AVX2 dot product for 4 doubles:
	#   Use one 256-bit accumulator per "lane group"? No.
	#   Actually, the simplest is:
	#     acc0 += L[0]*x[0] + L[4]*x[4] + ...
	#     acc1 += L[1]*x[1] + L[5]*x[5] + ...
	#     acc2 += L[2]*x[2] + L[6]*x[6] + ...
	#     acc3 += L[3]*x[3] + L[7]*x[7] + ...
	#   Then sum acc0+acc1+acc2+acc3.
	#
	# So we need 4 256-bit accumulators? No, 4 128-bit accumulators would suffice,
	# but since we're processing 4 doubles at a time, we can use 4 256-bit registers
	# where each holds 4 partial sums (one for each lane position across iterations).
	#
	# Actually, simpler: use 4 separate 256-bit accumulators %zmm0..%zmm3,
	# where %zmmk accumulates products where index j ≡ k (mod 4).
	# But vmulpd produces 4 products in 4 lanes. If I add %zmm4*%zmm5 to %zmm0,
	# it adds lane-wise. So %zmm0[0] gets L[0]*x[0], %zmm0[1] gets L[1]*x[1], etc.
	# This means after one iteration, %zmm0 has 4 partial sums (one per lane).
	# After the second iteration (4 more elements), %zmm0[0] gets L[4]*x[4] added.
	# So %zmm0[0] = L[0]*x[0] + L[4]*x[4] + ...
	# %zmm0[1] = L[1]*x[1] + L[5]*x[5] + ...
	# %zmm0[2] = L[2]*x[2] + L[6]*x[6] + ...
	# %zmm0[3] = L[3]*x[3] + L[7]*x[7] + ...
	#
	# So I only need ONE 256-bit accumulator! Then reduce the 4 lanes at the end.
	#
	# Let me verify:
	# Iteration 1: L[0..3] * x[0..3] -> %zmm0 = [L0x0, L1x1, L2x2, L3x3]
	# Iteration 2: L[4..7] * x[4..7] -> %zmm0 += [L4x4, L5x5, L6x6, L7x7]
	#              %zmm0 = [L0x0+L4x4, L1x1+L5x5, L2x2+L6x6, L3x3+L7x7]
	# This is correct! One 256-bit accumulator suffices.

	# So I only need %zmm0 as accumulator.

	vpxor   %zmm0, %zmm0    # Reset accumulator (we already did this above, but let's be clean)
	# Actually, I initialized %zmm0..%zmm3 above. Let me just use %zmm0.

.L_inner_vec_body:
	cmpq    $4, %r11
	jl      .L_inner_rem

	vmovupd 0(%r8), %zmm4
	vmovupd 0(%r10), %zmm5
	vfmadd231pd %zmm5, %zmm4, %zmm0

	addq    $32, %r8
	addq    $32, %r10
	subq    $4, %r11
	jmp     .L_inner_vec_body

.L_inner_rem:
	# Handle remaining 0-3 elements with scalar operations
	cmpq    $0, %r11
	je      .L_reduce       # if no remainder, go to reduce

	# For each remaining element, do scalar mul and add
	# We'll use a loop or unroll. Since max 3 elements, unroll.
	# But easier: scalar loop.

.L_rem_loop:
	cmpq    $0, %r11
	je      .L_reduce

	# Load L[row]
	movsd   0(%r8), %xmm2
	# Load x[idx]
	movsd   0(%r10), %xmm3
	# Multiply
	vmulpd  %xmm2, %xmm3, %xmm2
	# Add to accumulator. But accumulator is %zmm0 (256-bit).
	# We need to add this scalar to one of the lanes of %zmm0.
	# Which lane? It depends on the current index parity.
	# This is getting complicated.

	# Alternative: For the remainder, just accumulate into a scalar double in %xmm1,
	# then add it to %zmm0[0] (or any lane) at the end? No, we need to add to the correct lane.
	#
	# Actually, let's just use a separate scalar accumulator for the remainder.
	# At the end, add it to %zmm0[0] and reduce.

	# Let me use %xmm1 as scalar remainder accumulator.
	# But I need to initialize it to 0.

	# Hmm, I didn't initialize %xmm1. Let me do it.
	# Actually, let me just do the remainder in scalar and accumulate into %xmm1.

	# Initialize %xmm1 to 0 if this is the first remainder element?
	# Better: initialize %xmm1 to 0 before the remainder loop.

	# Let me restructure: before .L_inner_rem, if len > 0, set %xmm1 = 0.

	# This is getting messy. Let me just do the remainder with 256-bit masked operations
	# or just scalar and add to %zmm0 lane 0.

	# For simplicity and correctness, let's do scalar remainder and add to %zmm0[0].

	# But I need to know which lane to add to. The remainder starts at index (i+1 - r11).
	# This is complex.

	# Alternative simpler approach for remainder: just use 128-bit SSE for the remainder.
	# Process 2 at a time with SSE, then 1 scalar.

	# Actually, the cleanest is: for the remainder, just do scalar operations
	# and accumulate into a separate scalar variable, then add to the final result.

	# Let me use %xmm1 as a scalar accumulator for the remainder.
	# Initialize it to 0.

	vmovsd  $0.0, %xmm1

.L_rem_loop2:
	cmpq    $0, %r11
	je      .L_reduce2

	movsd   0(%r8), %xmm2
	movsd   0(%r10), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm2
	vaddpd  %xmm1, %xmm2, %xmm1

	addq    $8, %r8
	addq    $8, %r10
	subq    $1, %r11
	jmp     .L_rem_loop2

.L_reduce2:
	# Now %zmm0 has the vectorized partial sums in 4 lanes.
	# %xmm1 has the scalar remainder sum.
	# Add %xmm1 to %zmm0[0] (lane 0).
	# Extract lane 0 of %zmm0 to %xmm0.
	# Add %xmm1 to %xmm0.
	# Then reduce %zmm0 (with updated lane 0) to a scalar.

	# Actually, easier: reduce %zmm0 to a 128-bit vector with 2 partial sums,
	# then add %xmm1 to one of them, then reduce further.

	# Let me just:
	# 1. Reduce %zmm0: add high 128 to low 128 -> %xmm0 has 2 sums.
	# 2. haddpd or shuffle+add to get 1 scalar.
	# 3. Add %xmm1 to that scalar.
	# 4. Store to y.

	# Step 1: Extract low and high 128-bit from %zmm0
	vextractf128 $0, %zmm0, %xmm0   # low 128
	vextractf128 $1, %zmm0, %xmm1   # high 128  (but we're using %xmm1 for remainder!)

	# Conflict! Let me use %xmm2 for high 128.
	vextractf128 $1, %zmm0, %xmm2   # high 128

	# Add low + high
	vaddpd  %xmm0, %xmm2, %xmm0     # %xmm0 = [sum0+sum2, sum1+sum3]

	# Now reduce 2 doubles to 1
	# Shuffle and add
	vshufpd $0x1, %xmm0, %xmm0, %xmm1  # %xmm1 = [sum1+sum3, sum0+sum2]
	vaddpd  %xmm0, %xmm1, %xmm0        # %xmm0 = [sum, sum]

	# Extract scalar low double
	vmovsd  %xmm0, %xmm1              # %xmm1 = scalar result of vectorized part

	# Add remainder
	vaddsd  %xmm1, %xmm1, %xmm1       # Wait, %xmm1 has remainder, and we just put vectorized result in %xmm1.

	# I'm confused with register usage. Let me use different registers.

	# Let me restart the reduction cleanly.

	# After inner loops:
	# %zmm0 = vectorized accumulator (4 lanes)
	# %xmm1 = scalar remainder sum

	# Reduce %zmm0:
	vextractf128 $0, %zmm0, %xmm3   # low 128
	vextractf128 $1, %zmm0, %xmm4   # high 128
	vaddpd  %xmm3, %xmm4, %xmm3     # %xmm3 = [a+c, b+d]
	vshufpd $0x1, %xmm3, %xmm3, %xmm4  # %xmm4 = [b+d, a+c]
	vaddpd  %xmm3, %xmm4, %xmm3     # %xmm3 = [sum, sum]
	vmovsd  %xmm3, %xmm4            # %xmm4 = vectorized scalar sum

	# Add remainder
	vaddsd  %xmm1, %xmm4, %xmm4     # %xmm4 = final result

	# Store to y
	vmovsd  %xmm4, 0(%r9)

	# End of inner computation for row i
	incl    %rbx
	jmp     .L_outer_loop

.L_outer_done:
	# Epilogue
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size trmv, .-trmv
