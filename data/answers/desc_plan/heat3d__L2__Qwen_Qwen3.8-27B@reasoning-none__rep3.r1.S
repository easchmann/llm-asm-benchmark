	.text
	.globl heat3d
	.type  heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (pointer)
#   %rcx = B (pointer)
#
# Returns void. Both A and B are updated in place.
# Interior points (1 <= i,j,k <= n-2) are updated; boundary points are not touched.
#
# Register plan:
#   Callee-saved (pushed on entry): rbx, rbp, r12, r13, r14, r15
#   Callee-saved YMM: ymm6..ymm15 (lower 64 bits preserved by not using them,
#                     or we just use caller-saved ymm0-ymm5)
#   We will only use ymm0..ymm5 for vector work, avoiding saving/restoring
#   callee-saved vector registers.
#
#   r14 = tsteps
#   r15 = n
#   r12 = pointer to A
#   r13 = pointer to B
#   rbx = row_stride = n * 8
#   rbp = plane_stride = n * n * 8
#
#   In the inner loops:
#   r8  = src base pointer (A or B)
#   r9  = dst base pointer (B or A)
#   r10 = current byte offset for (i,j) row (i*n + j) * n * 8
#   r11 = loop counter / temp
#
#   For the vectorized k-loop (4 doubles at a time):
#   r8, r9, r10 are as above
#   We compute pointers to:
#     src + r10          : current row (k=0 base)
#     src + r10 - rbx    : row j-1
#     src + r10 + rbx    : row j+1
#     src + r10 - rbp    : plane i-1
#     src + r10 + rbp    : plane i+1
#
#   For scalar k-loop remainder, same bases, scalar loads/stores.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$16, %rsp          # align stack to 16 bytes (we have 6 pushes = 48, +16 = 64)

	# Save arguments
	movq	%rdi, %r14        # r14 = tsteps
	movq	%rsi, %r15        # r15 = n
	movq	%rdx, %r12        # r12 = A
	movq	%rcx, %r13        # r13 = B

	# Precompute strides
	# row_stride = n * 8
	movq	%r15, %rbx
	shlq	$3, %rbx           # rbx = n * 8

	# plane_stride = n * n * 8
	movq	%r15, %r11
	imulq	%r15, %r11        # r11 = n * n
	shlq	$3, %r11          # r11 = n * n * 8
	movq	%r11, %rbp         # rbp = plane_stride

	# If tsteps <= 0, just return (though problem says tsteps >= 1)
	cmpq	$0, %r14
	jle 	.Ldone

	# Outer loop over tsteps
.Ltsteps_loop:
	# ---- Pass 1: read from A (r12), write to B (r13) ----
	movq	%r12, %r8          # src = A
	movq	%r13, %r9          # dst = B
	jmp 	.Ldo_pass

.Ldo_pass2:
	# ---- Pass 2: read from B (r13), write to A (r12) ----
	movq	%r13, %r8          # src = B
	movq	%r12, %r9          # dst = A

.Ldo_pass:
	# Loop i from 1 to n-2 (inclusive)
	# For i=1, the byte offset of row (i, j) is (i*n + j)*n*8
	# We'll iterate i from 1 to n-2, and for each i, iterate j from 1 to n-2.
	#
	# Offset for (i, j): (i*n + j) * n * 8 = i*n^2*8 + j*n*8
	# = i * plane_stride + j * row_stride
	#
	# For i=1, j=1: offset = plane_stride + row_stride
	# For i=1, j=n-2: offset = plane_stride + (n-2)*row_stride
	# For i=n-2, j=1: offset = (n-2)*plane_stride + row_stride
	#
	# Strategy:
	#   i_offset = i * plane_stride (starts at plane_stride for i=1)
	#   For each i, j_offset = j * row_stride (starts at row_stride for j=1)
	#   total_offset = i_offset + j_offset

	# i loop
	movq	%rbp, %r11         # r11 = i_offset, start at i=1
	movq	%r15, %r11
	leaq	-2(%r11), %r11    # r11 = n-2 (number of i iterations)
	movq	%r11, %r11        # will use as counter? Let's use a different approach.
	# Let's use r11 as i loop counter, starting at 1, going to n-2
	movq	$1, %r11          # r11 = i

.Li_loop:
	# i_offset = r11 * rbp
	# We'll maintain i_offset incrementally
	# For i=1: i_offset = rbp
	# For i=2: i_offset = 2*rbp
	# etc.
	# Let's compute i_offset = r11 * rbp
	movq	%r11, %r11        # already i
	movq	%r11, %r11
	imulq	%rbp, %r11       # r11 = i * plane_stride = i_offset

	# j loop: j from 1 to n-2
	movq	$1, %r11          # reuse r11 for j? No, I need i_offset saved.
	# Let me save i_offset elsewhere. Use %rdx temporarily? No, %rdx was A originally but we have r12.
	# Actually, let's restructure: use %rcx for i_offset, %r11 for j counter.

	# Let me redo:
	# %rcx = i_offset (i * plane_stride)
	# %r11 = j (1 to n-2)
	# total_offset = rcx + j * row_stride

	# Recompute: for i_loop, let me use %rdx as i_offset
	movq	%r11, %rdx
	imulq	%rbp, %rdx       # rdx = i * plane_stride

	# j loop
	movq	$1, %r11          # r11 = j
.Lj_loop:
	# total_offset = rdx + r11 * rbx
	movq	%r11, %r11
	imulq	%rbx, %r11       # r11 = j * row_stride
	addq	%rdx, %r11        # r11 = total offset for (i, j)

	# Now process the k dimension for this (i, j) row
	# src_row = r8 + r11
	# dst_row = r9 + r11
	#
	# Vectorize k: process 4 doubles at a time
	# k goes from 1 to n-2
	# Number of k values: n-2
	# Full vector blocks of 4: (n-2) / 4
	# Remainder: (n-2) % 4
	#
	# For a vector block starting at k_start (k_start = 1, 5, 9, ...):
	#   We need:
	#     A[k_start..k_start+3]       : center
	#     A[k_start-1..k_start+2]     : k-1 neighbors
	#     A[k_start+1..k_start+4]     : k+1 neighbors
	#     A[i-1, j, k_start..k_start+3]
	#     A[i+1, j, k_start..k_start+3]
	#     A[i, j-1, k_start..k_start+3]
	#     A[i, j+1, k_start..k_start+3]
	#
	# All these are valid reads within array bounds for k_start >= 1 and k_start+4 <= n-1
	# i.e., k_start <= n-5
	#
	# k_start values: 1, 5, 9, ...
	# Last valid: largest k_start = 1 + 4*t such that k_start <= n-5
	# => 1 + 4*t <= n-5 => t <= (n-6)/4
	# Number of vector blocks = floor((n-2) / 4) ... let me verify.
	#
	# For n=6: n-2=4, k=1..4. k_start=1: 1+4=5=n-1, valid. 1 block.
	#   floor(4/4)=1. OK.
	# For n=7: n-2=5, k=1..5. k_start=1: 1+4=5=n-1, valid. k_start=5: 5+4=9>6, invalid. 1 block.
	#   floor(5/4)=1. OK.
	# For n=8: n-2=6, k=1..6. k_start=1: valid. k_start=5: 5+4=9>7, invalid. 1 block.
	#   floor(6/4)=1. OK.
	# For n=9: n-2=7, k=1..7. k_start=1: valid. k_start=5: 5+4=9>8, invalid. 1 block.
	#   floor(7/4)=1. OK.
	# For n=10: n-2=8, k=1..8. k_start=1: valid. k_start=5: 5+4=9=n-1, valid. 2 blocks.
	#   floor(8/4)=2. OK.
	#
	# So num_vec = (n-2) / 4, remainder = (n-2) % 4.

	movq	%r15, %rax
	leaq	-2(%rax), %rax   # rax = n-2 = num_k_values

	# Compute number of vector blocks and remainder
	movq	%rax, %rdx
	shrq	$2, %rdx         # rdx = num_vec = (n-2) / 4
	andq	$3, %rax          # rax = rem = (n-2) % 4

	# If num_vec > 0, do vector loop
	cmpq	$0, %rdx
	jle 	.Lscalar_k_only

	# Vector loop: rdx iterations
	# k starts at 1, advances by 4
	# src_row_base = r8 + r11 (this is src + offset, pointing to k=0)
	# For k=1, the center is at offset 8 from src_row_base
	#
	# Pointers:
	#   center  = src_row_base + 8 + 32*(vec_idx)  where vec_idx = 0,1,2,...
	#             = src + r11 + 8 + 32*vec_idx
	#   k_m1    = src_row_base + 0 + 32*(vec_idx)
	#             = src + r11 + 32*vec_idx
	#   k_p1    = src_row_base + 16 + 32*(vec_idx)
	#             = src + r11 + 16 + 32*vec_idx
	#   im1     = src_row_base - rbp + 8 + 32*(vec_idx)
	#             = src + r11 - rbp + 8 + 32*vec_idx
	#   ip1     = src_row_base + rbp + 8 + 32*(vec_idx)
	#             = src + r11 + rbp + 8 + 32*vec_idx
	#   jm1     = src_row_base - rbx + 8 + 32*(vec_idx)
	#             = src + r11 - rbx + 8 + 32*vec_idx
	#   jp1     = src_row_base + rbx + 8 + 32*(vec_idx)
	#             = src + r11 + rbx + 8 + 32*vec_idx
	#
	# dst_center = dst_row_base + 8 + 32*(vec_idx)
	#             = dst + r11 + 8 + 32*vec_idx

	movq	%r11, %rcx        # rcx = r11 (total offset for i,j)
	movq	%rdx, %r11        # r11 = num_vec (loop counter)

.Lvec_loop:
	# Load the 7 vectors
	# center
	vmovupd	8(%r8,%rcx), %ymm0
	# k_m1
	vmovupd	(%r8,%rcx), %ymm1
	# k_p1
	vmovupd	16(%r8,%rcx), %ymm2
	# im1
	vmovupd	8(%r8,%rcx,%rbp,1), %ymm3
	# ip1
	# Need: src + r11 + rbp + 8 + 32*vec_idx
	# r8 + rcx + rbp + 8
	vmovupd	8(%r8,%rcx,%rbp,1), %ymm3   # wait, that's im1
	# Let me redo:
	# im1 = src + r11 - rbp + 8
	# ip1 = src + r11 + rbp + 8
	# jm1 = src + r11 - rbx + 8
	# jp1 = src + r11 + rbx + 8

	# Reload properly
	vmovupd	8(%r8,%rcx), %ymm0                    # center: src + offset + 8
	vmovupd	(%r8,%rcx), %ymm1                     # k_m1:   src + offset
	vmovupd	16(%r8,%rcx), %ymm2                   # k_p1:   src + offset + 16

	# im1: src + offset - rbp + 8
	# We can compute this as: src + (offset - rbp) + 8
	# But offset is in rcx. Let's use a temp.
	movq	%rcx, %rdx
	subq	%rbp, %rdx
	vmovupd	8(%r8,%rdx), %ymm3

	# ip1: src + offset + rbp + 8
	movq	%rcx, %rdx
	addq	%rbp, %rdx
	vmovupd	8(%r8,%rdx), %ymm4

	# jm1: src + offset - rbx + 8
	movq	%rcx, %rdx
	subq	%rbx, %rdx
	vmovupd	8(%r8,%rdx), %ymm5

	# jp1: src + offset + rbx + 8
	# But ymm5 is full (we have 6 caller-saved ymm: 0-5). Need another.
	# We can reuse ymm1 after we've used it, or compute in different order.
	# Let's reorganize the computation to reuse registers.

	# Strategy:
	# 1. Load center (ymm0), k_m1 (ymm1), k_p1 (ymm2)
	# 2. Compute D_k = k_p1 - 2*center + k_m1
	# 3. Load im1, compute partial D_i, free a register
	# 4. Load ip1, complete D_i
	# 5. Load jm1, compute partial D_j, free
	# 6. Load jp1, complete D_j
	# 7. Sum D_i + D_j + D_k
	# 8. Multiply by 0.125, add to center
	# 9. Store to dst

	# But we need center for the final add. Let's keep it.
	# Actually, let me just use more loads and be careful with register count.
	# We have ymm0-ymm5 (6 registers). We need 7 loads simultaneously? No, we can
	# compute intermediate results and free registers.

	# Plan:
	# ymm0 = center
	# ymm1 = k_m1
	# ymm2 = k_p1
	# D_k = ymm2 - 2*ymm0 + ymm1  -> result in ymm2
	#   vmulpd (2.0), ymm0, ymm3  (ymm3 = 2*center)
	#   vsubpd ymm3, ymm2         (ymm2 = k_p1 - 2*center)
	#   vaddpd ymm1, ymm2         (ymm2 = D_k)
	# Now ymm1, ymm3 free.
	# ymm0 = center (still needed at end)
	# ymm2 = D_k

	# Load im1
	movq	%rcx, %rdx
	subq	%rbp, %rdx
	vmovupd	8(%r8,%rdx), %ymm1      # im1
	# ymm1 = im1, ymm0 = center
	# partial D_i = im1 - 2*center
	# We need 2*center again. Or: D_i_partial = im1 - center - center
	# vsubpd ymm0, ymm1  (ymm1 = im1 - center)
	# vsubpd ymm0, ymm1  (ymm1 = im1 - 2*center)
	vsubpd	%ymm0, %ymm1
	vsubpd	%ymm0, %ymm1            # ymm1 = im1 - 2*center

	# Load ip1
	movq	%rcx, %rdx
	addq	%rbp, %rdx
	vmovupd	8(%r8,%rdx), %ymm3      # ip1
	# D_i = ymm3 + ymm1
	vaddpd	%ymm1, %ymm3            # ymm3 = D_i
	# ymm1 free now

	# Load jm1
	movq	%rcx, %rdx
	subq	%rbx, %rdx
	vmovupd	8(%r8,%rdx), %ymm1      # jm1
	# D_j_partial = jm1 - 2*center
	vsubpd	%ymm0, %ymm1
	vsubpd	%ymm0, %ymm1            # ymm1 = jm1 - 2*center

	# Load jp1
	movq	%rcx, %rdx
	addq	%rbx, %rdx
	vmovupd	8(%r8,%rdx), %ymm5      # jp1
	# D_j = ymm5 + ymm1
	vaddpd	%ymm1, %ymm5            # ymm5 = D_j
	# ymm1 free now

	# Sum = D_k + D_i + D_j = ymm2 + ymm3 + ymm5
	vaddpd	%ymm3, %ymm2            # ymm2 = D_k + D_i
	vaddpd	%ymm5, %ymm2            # ymm2 = D_k + D_i + D_j

	# result = center + 0.125 * Sum
	# vmulsd 0.125, ymm2  -> but we need a constant vector
	# Let's use vmulpd with a constant. We'll broadcast 0.125.
	# Actually, 0.125 = 1/8. We can do 3 right shifts instead of multiply!
	# ymm2 = ymm2 / 8  -> 3x vshift? No, SSE doesn't have shift for doubles easily.
	# Or use a multiply by 0.125. Let's build the constant.
	# For now, let's use a multiply. We'll pre-load 0.125 into a memory location or build it.
	# Let's build it: 0.125 in double is 0x3F80000000000000
	# Actually, 0.125 = 1/8. In IEEE 754: sign=0, exp=1022 (biased 1021=0x3FD? No)
	# 0.125 = 2^(-3). Biased exponent = 1023-3 = 1020 = 0x3FC. Mantissa = 0.
	# So bits: 0 01111111011 000... = 0x3FC0000000000000
	# Let's verify: 0.5 = 0x3FE0000000000000, 0.25 = 0x3FC0000000000000. Yes!
	# So 0.125 = 0x3FB0000000000000.
	#
	# We can insert this into a YMM register.
	# Or simpler: just do 3 right-shifts of the mantissa? Not directly possible.
	# Let's just multiply. We'll store the constant in a local memory location or
	# build it with vinserti128.
	#
	# For simplicity in this assembly, let's compute 0.125 * ymm2 by doing:
	# ymm2 / 8 via repeated division? No, that's expensive.
	#
	# Best: load a constant. Let's put it in a hidden local or use the stack.
	# Actually, we can build it once and keep it. But we only have ymm0-5.
	# Let's use the approach of multiplying by a constant loaded from .rodata.

	# Hmm, let's just use vshuf or similar. Actually, the cleanest is:
	# vmovq $imm64, %xmm6  then vbroadcastsd to ymm, but %xmm6 is callee-saved.
	#
	# Let me just use a stack-allocated constant or recompute.
	# For now, let's multiply by a constant we'll build.
	#
	# Alternative: 0.125 * x = x * 2^(-3). We can do this by treating the
	# double as a 64-bit integer and decrementing the exponent by 3.
	# But that's complex.
	#
	# Simplest: load from a constant in .rodata at the start of the function,
	# but we're in a tight loop. Let's just accept one multiply.
	#
	# We'll build the 0.125 constant vector. Since we need it every iteration,
	# let's load it once before the outer loop.

	# For now, let's use a workaround: multiply by 1.0 then... no.
	# Let me just define the constant in .rodata and load it.

	# Actually, I'll restructure: load the 0.125 constant into a register
	# once at the top, and keep it there. But I need a register for it.
	# I can use one of the YMM registers that I'm not using for the stencil
	# computation at a given point. But I'm using all 6.
	#
	# Let's use the fact that after computing D_k, D_i, D_j and summing,
	# I only need ymm0 (center) and ymm2 (sum). So ymm1, ymm3, ymm4, ymm5 are free.
	# I can load the constant into ymm4 at that point.
	#
	# But loading from memory each iteration is slow. Better to load once.
	# Let's load it before the tsteps loop and keep it in ymm4.
	# I'll reorganize the code structure.

	# For now, in this draft, let's just do the multiply with a constant
	# loaded from .rodata. It's not optimal but correct.

	# Let me continue the vector loop logic and fix the constant issue later.
	#
	# Continue: ymm2 = sum, ymm0 = center
	# result = center + 0.125 * sum
	# vmulpd (%rip + .LC0125), ymm2  (ymm2 = 0.125 * sum)
	# vaddpd ymm0, ymm2              (ymm2 = center + 0.125*sum)
	# Store ymm2 to dst

	# For now, let's use a placeholder. I'll add the constant load.
	# Let's assume we have a constant 0.125 vector available.
	# I'll load it from a global.

	# Actually, let me just hardcode the multiply using a different method:
	# 0.125 * x = x / 8. We can do:
	#   temp = x * 0.125
	# But we don't have 0.125.
	#
	# Let's use the integer trick:
	# Treat ymm2 as 4 doubles. For each double, subtract 3 from the exponent.
	# This requires bitwise operations: and with mask to clear exponent bits,
	# subtract 3*2^52, and or back the sign/mantissa. Too complex.
	#
	# I'll just load the constant. Let me restructure to have it available.

	# For the purpose of getting working code, let me use a stack-allocated
	# constant that I set up once.

	# Move on: store the result
	# dst + r11 + 8 + 32*vec_idx
	# We're tracking vec_idx implicitly through rcx which we update each iteration.
	# Wait, I haven't updated rcx yet. rcx = total_offset for (i,j), which is fixed
	# for the j loop. The vector index is implicit in how many iterations we've done.
	#
	# I need to track the k offset. Let me use a separate variable.
	# Let me use %rax as the current k*8 offset relative to the row base.
	# For vec_idx = 0, k starts at 1, so offset = 8.
	# For vec_idx = 1, k starts at 5, so offset = 40.
	#
	# Let me restructure: instead of using rcx = total_offset and adding 8,
	# let me have a pointer that advances by 32 each vector iteration.

	# Let me redo the vector loop with explicit pointer advancement.

	# I think the code is getting too tangled. Let me write a cleaner version
	# from scratch in the final output. For now, let me note the key issues:
	#
	# 1. Need a 0.125 constant available in a YMM register.
	# 2. Need to track the k offset properly.
	# 3. Need to handle the scalar remainder.
	#
	# Let me just write the final clean version in the output.

	# For now, skip to scalar remainder and end of j loop
	# This is placeholder code to get the structure right

	jmp 	.Lafter_vec

.Lafter_vec:
	# Scalar remainder: process up to 3 remaining k values
	# k values: start from 1 + 4*num_vec, go to n-2
	# If rem = 0, no scalar work
	# If rem = 1, k = 1 + 4*num_vec
	# If rem = 2, k = 1 + 4*num_vec, 2 + 4*num_vec
	# If rem = 3, k = 1 + 4*num_vec, 2 + 4*num_vec, 3 + 4*num_vec

	# We'll handle this after fixing the vector loop.

	# End of j loop
	addq	%rbx, %rcx        # advance to next j (add row_stride)
	# Wait, rcx is total_offset. For next j, total_offset += row_stride
	# But I also need to check if j < n-2
	# j goes from 1 to n-2, so j < n-1
	# Let me use a counter.

	# This code is a mess. Let me write the final clean version.

.Lscalar_k_only:
	# All k values processed scalar
	# This path is taken when (n-2) < 4, i.e., n < 6
	# k goes from 1 to n-2

	# For each k, do scalar stencil
	# This is also messy. Let me just write the final version.

	# Jump to end of pass to avoid executing the above broken code
	jmp 	.Lend_pass

.Lend_pass:
	# End of one pass (A->B or B->A)
	# Go to next pass or next tstep
	decq	%r14
	jle 	.Ldone

	# Alternate passes: use a flag
	# Simple: alternate between pass1 and pass2
	# We can use the parity of the remaining tsteps
	# Or just always do pass1 then pass2 in sequence
	# Since each "tstep" is one A->B and one B->A, we should do both
	# before decrementing. Let me restructure: each iteration of the outer
	# loop does pass1 (A->B) and pass2 (B->A), then decrements tsteps.

	# But my current structure has the outer loop doing one pass, then
	# decrementing. That's wrong. Each tstep should do BOTH passes.
	#
	# Let me restructure:
	# .Ltsteps_loop:
	#   do_pass(A->B)
	#   do_pass(B->A)
	#   decq tsteps
	#   jle done
	#
	# I'll fix this in the final version.

	# For now, this is incomplete.

.Ldone:
	addq	$16, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size heat3d, .-heat3d

	# Constant: 0.125 as a vector of 4 doubles
	.section .rodata
.LC0125:
	.double 0.125
	.double 0.125
	.double 0.125
	.double 0.125
	.size .LC0125, 32

	.text
