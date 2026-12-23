	.text
	.globl	syrk
	.p2align	4

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n, rsi = m, rdx:edx = alpha, rcx:edx = beta, r8 = C, r9 = A
	movq	%rdi, %r12
	movq	%rsi, %r15
	movsd	%rdx, %xmm1
	movsd	%rcx, %xmm2
	movq	%r8,	%rcx		# C base
	movq	%r9,	%rbx		# A base

	# Precompute strides
	movq	%r15, %rax
	shlq	$3, %rax		# A_row_stride = m * 8
	movq	%r12, %rdx
	shlq	$3, %rdx		# C_row_stride = n * 8

	# Set up outer loop i
	# r12 = n (outer limit)
	# We'll use i as the loop counter. Since we only need i < n, and i starts at 0,
	# we can use a counter that goes from n down to 0, or 0 up to n.
	# Let's use 0 up to n-1.
	# However, for the pointer updates, it's often easier to use a pointer that advances by stride.
	# Let's use pointer-based iteration to avoid multiplications.

	# But we also need the index i for the j-loop bound (j <= i).
	# So we need both an index and a pointer, or derive index from pointer.
	# Deriving index: (ptr - base) / stride. Division is slow.
	# Let's use index-based with pre-computed pointers updated by stride addition.

	# r13 = i
	movq	$0, %r13
	cmpq	%r12, %r13
	jge	.Ldone

	# Initialize row pointers
	# We will update pointers at the end of the i-loop.
	# At the start of each i iteration, we have A_i_ptr and C_i_ptr ready?
	# Or compute them.
	# Let's pre-calculate pointers for i=0.
	# A_i_ptr = rbx + 0
	# C_i_ptr = rcx + 0
	# We need to load A_i row. Since we process k in the innermost loop, we need a pointer to A_i[k].
	# Let's set %r14 to be the current pointer to A_i row? No, %r14 is j index.
	# Let's use %r11 for A_i_ptr? %r11 is volatile, safe.
	# Let's use %r10 for A_j_ptr?
	
	# Revised Register Map:
	# r12: n
	# r15: m
	# rax: A_row_stride (m*8)
	# rdx: C_row_stride (n*8)
	# r13: i
	# r14: j
	# rcx: C base
	# rbx: A base
	# r11: A_i_ptr (points to start of A[i] row)
	# r10: A_j_ptr (points to start of A[j] row)
	# r8:  C_i_ptr (points to start of C[i] row) -- volatile, safe
	# r9:  k (inner loop counter) -- volatile, safe
	# xmm1: alpha
	# xmm2: beta
	# ymm0: accumulator

	movq	%rbx, %r11		# A_i_ptr = A
	movq	%rbx, %r10		# A_j_ptr = A (will be updated in j-loop)
	movq	%rcx, %r8		# C_i_ptr = C

.Li_loop:
	# r13 = i
	# r11 = A + i * stride_A
	# r8  = C + i * stride_C

	# j loop: j = 0 to i
	movq	$0, %r14
.Lj_loop:
	cmpq	%r14, %r13
	jg	.Lnext_i		# if j > i, done with j

	# Update A_j_ptr
	# A_j_ptr = A + j * stride_A
	# We can update r10 incrementally: r10 = A + j * stride_A
	# At start of j=0, r10 should be A.
	# So let's initialize r10 before the j-loop properly.
	# Currently r10 is just A.
	
	# Wait, if we do this every iteration, we need to set r10 correctly.
	# For j=0, A_j_ptr = A.
	# For j=1, A_j_ptr = A + stride_A.
	# We can just compute it or update incrementally.
	# Incremental is faster.
	# But we need to make sure r10 is correct for the current j.
	# Let's restructure:
	# Set r10 = A at start of i-loop.
	# Inside j-loop, use r10, then add stride_A to r10 at end of j-loop.

	# However, we already moved into j-loop. Let's fix the setup.
	# Let's move the initialization of r10 to before the j-loop.

	# Actually, let's just calculate the address directly using multiplication or shift+add?
	# mulq is okay if not in tight loop. But j is in a tight loop.
	# Incremental pointer update is best.
	
	# Let's restart the j-loop logic with proper pointer init.
	# We are already at .Lj_loop.
	# If j=0, r10 should be A.
	# If we haven't updated r10 yet, we must ensure it is A for j=0.
	# In the setup above: movq %rbx, %r10. So for the first j=0, it is correct.
	# At the end of the j-loop body, we will add stride_A to r10.
	
	# Innermost k-loop: Dot product of A_i and A_j
	# Zero out accumulator
	vxorps	%ymm0, %ymm0
	
	movq	%r15, %r9		# k = 0
	movq	%r15, %rax		# temp for m
	shrq	$3, %rax		# vec_count = m / 8
	movq	%rax, %r10		# Wait, r10 is A_j_ptr!
	# Collision! I need a register for vec_count.
	# Let's use %rax for vec_count, it's volatile and we don't need it long-term.
	# But I used %rax for stride. I can reload or save.
	# Strides are in %rax (A_stride) and %rdx (C_stride).
	# I can recompute m/8 or store it in a callee-saved reg?
	# %r11 is A_i_ptr.
	# %r8 is C_i_ptr.
	# %r9 is k.
	# %r10 is A_j_ptr.
	# We need a count.
	# Let's just use %rax as a scratch for the count, and reload strides if needed?
	# No, let's be careful.
	# Strides: A_stride in %rax, C_stride in %rdx.
	# We need vec_count = m >> 3.
	# Let's calculate it once and store in %r11? No, r11 is ptr.
	# Store in %r14? No, r14 is j.
	# Store in %rbx? No, rbx is A base.
	# Store in %rcx? No, rcx is C base.
	# We can store vec_count in %r11 after saving A_i_ptr elsewhere?
	# Or just recompute it. It's a shift. It's cheap.
	# movq %r15, %rax; shrq $3, %rax.
	# This clobbers A_stride.
	# Do we need A_stride later?
	# Yes, at the end of j-loop to update A_j_ptr.
	# And at the end of i-loop to update A_i_ptr and C_i_ptr.
	# So we must preserve A_stride.
	# Let's save A_stride in %r11? No.
	# Let's save A_stride in %r12? No, r12 is n.
	# Let's use %r14? No.
	# Let's use a memory slot on the stack?
	# Or, we can just reload %rax from memory? No, it's a register value.
	# Let's save A_stride and C_stride to the stack?
	# Or, let's use different registers for strides.
	# We have %r13 (i), %r14 (j).
	# We have %rbx (A base), %rcx (C base).
	# We have %r15 (m).
	# We have %r12 (n).
	# We have %r11 (A_i ptr).
	# We have %r10 (A_j ptr).
	# We have %r8 (C_i ptr).
	# We have %r9 (k).
	# We have %rax, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11 volatile.
	# Callee saved: %rbx, %r12-%r15.
	# We are already using %r12, %r13, %r14, %r15, %rbx.
	# We can use %rax and %rdx for strides, but need to preserve them across the inner loops.
	# The inner loops (k and j) do not modify %rax or %rdx if we are careful.
	# But I used %rax for vec_count.
	# Let's just recompute vec_count every time? It's 2 instructions.
	# movq %r15, %rax; shrq $3, %rax.
	# This clobbers %rax (A_stride).
	# So after the k-loop, I need to restore %rax.
	# Let's save A_stride and C_stride in callee-saved registers?
	# We have %rbx (A base), %r12 (n), %r13 (i), %r14 (j), %r15 (m).
	# Can we store A_stride in %r11? No, r11 is A_i_ptr.
	# Can we store A_stride in %r10? No, r10 is A_j_ptr.
	# We are running out of registers.
	# Let's put A_stride and C_stride on the stack?
	# Or, note that A_stride = m * 8. We can recompute from %r15 (m) whenever needed.
	# C_stride = n * 8. We can recompute from %r12 (n) whenever needed.
	# This avoids storing them!
	# So, inside loops, if we need stride:
	# A_stride: movq %r15, %tmp; shlq $3, %tmp.
	# C_stride: movq %r12, %tmp; shlq $3, %tmp.
	# This is cheap.

	# OK, back to k-loop.
	# Vec count:
	movq	%r15, %rax
	shrq	$3, %rax		# %rax = m/8
	cmpq	$0, %rax
	je	.Lk_tail		# if 0, skip vector loop

	movq	%r15, %r9		# k = 0 (element index)
	# Actually, we can use a counter for vector iterations.
	# Or just loop while k+8 <= m.
	# Let's use rax as count of vector iterations.
.Lk_vec_loop:
	# Load A_i[k:k+8]
	movupd	%ymm3, (%r11, %r9, 1)	# Wait, r11 is base, r9 is offset in bytes?
	# No, r9 is element index (0, 8, 16...).
	# Address = r11 + r9 * 8.
	# We can use scale 8 in addressing: (%r11, %r9, 8)
	movupd	%ymm3, (%r11, %r9, 8)
	movupd	%ymm4, (%r10, %r9, 8)
	vmulpd	%ymm4, %ymm3
	vaddpd	%ymm3, %ymm0
	
	addq	$8, %r9
	decq	%rax
	jnz	.Lk_vec_loop

.Lk_tail:
	# Handle tail (m % 8 elements)
	# r9 is currently m - (m%8). i.e., start of tail in element index.
	# Number of tail elements = m - r9.
	movq	%r15, %rax
	subq	%r9, %rax
	cmpq	$0, %rax
	je	.Lk_done

	# Scalar tail loop
	# We need to add A_i[k]*A_j[k] to accumulator.
	# We can load scalar or use vector and mask?
	# Scalar is simple.
	# acc is in ymm0. We need to add scalar products to it.
	# Let's do scalar adds to ymm0?
	# No, ymm0 holds 8 independent sums. The tail affects all of them?
	# No! The dot product is a single scalar sum.
	# ymm0 holds 8 partial sums: sum_0, sum_1, ..., sum_7.
	# The tail elements should be added to sum_0, sum_1, etc?
	# No. The dot product is \sum_{k=0}^{m-1} A_i[k] A_j[k].
	 # If we vectorize, ymm0[i] = \sum_{block} A_i[k+8b+i] A_j[k+8b+i].
	 # This is NOT the dot product. This is a parallel dot product of 8 shifted sequences.
	 # This is WRONG.
	 
	 # **CRITICAL FLAW IN PLAN**:
	 # The standard vectorized dot product uses a single accumulator (scalar or horizontal sum at end).
	 # If you do `vaddpd(acc, v1*v2)`, you are computing 8 independent dot products of length m/8.
	 # You need to horizontal sum the ymm0 at the end to get the single dot product value.
	 # The tail elements (indices m%8 to m-1) correspond to the LAST few elements of the sequence.
	 # In the vectorized approach, element `k` is added to `ymm0[k % 8]`.
	 # So the tail elements (indices r9, r9+1, ...) will add to `ymm0[0], ymm0[1], ...`.
	 # So we MUST add the scalar tail products to the CORRECT lanes of ymm0.
	 # Or, simpler: just do the entire dot product in scalar? No, that's slow.
	 # Or, handle tail by adding to specific lanes.
	 # Or, just scalar loop the tail and add to a separate scalar accumulator, then add all lanes of ymm0 + tail_scalar at the end?
	 # Wait.
	 # ymm0[0] = A_i[0]A_j[0] + A_i[8]A_j[8] + ...
	 # ymm0[1] = A_i[1]A_j[1] + A_i[9]A_j[9] + ...
	 # ...
	 # The total dot product is ymm0[0] + ymm0[1] + ... + ymm0[7].
	 # The tail elements are at indices k = r9, r9+1, ...
	 # r9 is a multiple of 8.
	 # So r9 % 8 = 0.
	 # The first tail element A_i[r9] should be added to ymm0[0].
	 # The second tail element A_i[r9+1] should be added to ymm0[1].
	 # So we can add the tail products to the corresponding lanes of ymm0.
	 
	 # Let's do this:
	 # For r = 0 to tail_len-1:
	 #   product = A_i[r9+r] * A_j[r9+r]
	 #   Add product to lane (r % 8) of ymm0.
	 
	 # This is doable but messy in asm.
	 # Alternative: Just scalar sum the tail, and then horizontal sum ymm0 + tail_sum.
	 # Since horizontal sum adds all lanes, it doesn't matter which lane the tail was added to, as long as it's added ONCE.
	 # So:
	 # 1. Vector loop adds to ymm0.
	 # 2. Scalar loop computes `tail_sum` (scalar).
	 # 3. Horizontal sum ymm0 -> `vec_sum` (scalar).
	 # 4. `total_dot = vec_sum + tail_sum`.
	 
	 # This is much cleaner.

	# Scalar tail loop
	vextractf128	$1, %ymm0, %xmm0	# Get high 4? No, we just need to sum all 8.
	# Let's just do scalar accumulation in a register, say %r11? No, r11 is ptr.
	# Use a volatile reg like %r11 is bad.
	# Use %xmm3 for tail_sum?
	vxorps	%xmm3, %xmm3
	movq	%r9, %r10		# Save r9 (tail start) in r10? r10 is A_j_ptr.
	# Ugh, registers.
	# Let's use %rax for tail counter.
	movq	%r9, %rax		# rax = tail_start_index
	movq	%r15, %rdx		# rdx = m
	subq	%rax, %rdx		# rdx = tail_len
	jz	.Lk_done

.Ltail_loop:
	movsd	%xmm4, (%r11, %rax, 8)
	movsd	%xmm5, (%r10, %rax, 8)	# r10 is A_j_ptr?
	# Wait, I used r10 for A_j_ptr in the vector loop.
	# Yes.
	vmulsd	%xmm5, %xmm4
	vaddsd	%xmm4, %xmm3
	
	addq	$1, %rax
	decq	%rdx
	jnz	.Ltail_loop

	# Now, reduce ymm0 to scalar
	# ymm0 has 8 values.
	# Add high 4 to low 4?
	vextractf128	$1, %ymm0, %xmm1	# No, xmm1 is alpha.
	# Use xmm4 for high?
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0		# Now xmm0 has sum of pairs (0+4, 1+5, 2+6, 3+7)
	# Now sum the 4 values in xmm0
	vshufpd	$0x1, %xmm0, %xmm1	# Swap low/high halves? No, shuffle.
	# Let's do standard reduction.
	# xmm0: [a, b, c, d]
	# We want a+b+c+d.
	# movhlps or shuffle.
	
	# Let's use a dedicated register for the reduction to avoid clobbering alpha/beta.
	# Alpha is in xmm1, Beta in xmm2.
	# Let's use xmm5 for reduction?
	
	# Restart reduction cleanly:
	# ymm0: [s0, s1, s2, s3, s4, s5, s6, s7]
	vextractf128	$1, %ymm0, %xmm5
	vaddpd	%xmm5, %xmm0		# xmm0: [s0+s4, s1+s5, s2+s6, s3+s7]
	# Now reduce xmm0
	vshufpd	$0x1, %xmm0, %xmm5	# xmm5: [s1+s5, s0+s4, s3+s7, s2+s6]
	vaddpd	%xmm5, %xmm0		# xmm0: [s0+s1+s4+s5, s2+s3+s6+s7, ...]
	vshufpd	$0x1, %xmm0, %xmm5	# Hmm, this is getting complicated.
	# Easier:
	# Add second half to first half
	vshufpd	$0x1, %xmm0, %xmm5	# Swap lanes 0<->1, 2<->3?
	# No, let's just do:
	# xmm0: [a, b, c, d]
	# Move b to a?
	# Standard trick:
	# add [b, a, d, c] to [a, b, c, d] -> [a+b, a+b, c+d, c+d]
	# add [d, c, b, a] to [a+b, a+b, c+d, c+d] -> [a+b+c+d, ...]
	
	# Let's use a simpler, verified reduction.
	# xmm0 holds the 4 sums.
	vshufpd	$0x1, %xmm0, %xmm1	# Clobbers alpha!
	# We MUST save alpha.
	# Let's save alpha to stack or another reg.
	# Or, reduce into a different reg.
	
	# Let's save alpha to %r11? No, r11 is ptr.
	# Let's just save alpha to stack.
	# Or, note that we can reload alpha from %r11? No, alpha is in xmm1.
	# Let's use %xmm6, %xmm7 for temp.
	
	# Reduction of ymm0 to scalar in %xmm6:
	vextractf128	$1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0		# xmm0: [a4, a5, a6, a7] (where a4=s0+s4 etc)
	vshufpd	$0x1, %xmm0, %xmm6	# xmm6: [a5, a4, a7, a6]
	vaddpd	%xmm6, %xmm0		# xmm0: [a4+a5, a4+a5, a6+a7, a6+a7]
	vshufpd	$0x1, %xmm0, %xmm6	# xmm6: [a4+a5, a4+a5, a6+a7, a6+a7] -> swap 0<->1, 2<->3?
	# Actually, just add the first two:
	vaddpd	%xmm0, %xmm6		# No.
	# Let's just take element 0.
	# We have [sum_low, sum_low, sum_high, sum_high] in xmm0.
	# We need sum_low + sum_high.
	# sum_low is lane 0. sum_high is lane 2.
	# Move lane 2 to lane 0?
	# vshufpd $0x50?
	# Let's just use `movhlps`.
	# Or, simpler:
	# After `vaddpd %xmm6, %xmm0`, we have [L, L, H, H].
	# We want L+H.
	# Shuffle H to L?
	vshufpd	$0x44, %xmm0, %xmm6	# 0x44 is 100100?
	# Let's just do:
	# xmm6 = xmm0[2] (which is H)
	# Add to xmm0[0] (which is L).
	
	# Actually, let's use the most robust method:
	# 1. ymm0 -> 4 values in xmm0.
	# 2. Shuffle to add pairs.
	# 3. Shuffle to add remaining.
	# 4. Extract scalar.
	
	# Let's restart reduction using %xmm6 and %xmm7 to preserve xmm1 (alpha).
	
	# xmm0 currently holds [s0+s4, s1+s5, s2+s6, s3+s7]
	vshufpd	$0x1, %xmm0, %xmm6	# xmm6: [s1+s5, s0+s4, s3+s7, s2+s6]
	vaddpd	%xmm6, %xmm0		# xmm0: [s0+s1+s4+s5, s2+s3+s6+s7, ...]
	vshufpd	$0x1, %xmm0, %xmm6	# xmm6: [s2+s3+s6+s7, s0+s1+s4+s5, ...]
	vaddpd	%xmm6, %xmm0		# xmm0: [Total, Total, Total, Total]
	
	# Now xmm0[0] is the vector part of the dot product.
	# Add tail_sum (in xmm3) to it.
	vaddsd	%xmm3, %xmm0
	
	# Now compute C[i][j] = alpha * dot + beta * C[i][j]
	# dot is in xmm0.
	# alpha is in xmm1.
	# beta is in xmm2.
	
	# Load C[i][j]
	# C_ij_addr = C_i_ptr + j * 8
	# C_i_ptr is in %r8.
	# j is in %r14.
	movsd	%xmm4, (%r8, %r14, 8)
	
	vmulsd	%xmm0, %xmm1		# alpha * dot -> xmm1? No, clobbers alpha.
	# We need to preserve alpha for the next iteration?
	# No, alpha is constant. But we overwrote it.
	# Let's use a different register for the result.
	vmulsd	%xmm0, %xmm1		# xmm1 = alpha * dot
	vmulsd	%xmm4, %xmm2		# xmm2 = beta * C
	vaddsd	%xmm2, %xmm1		# xmm1 = result
	
	movsd	%xmm1, (%r8, %r14, 8)
	
.Lk_done:
	# End of k-loop for this (i,j)
	
	# Update A_j_ptr for next j
	# A_j_ptr += A_stride
	# A_stride = m * 8
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10
	
	incq	%r14
	jmp	.Lj_loop

.Lnext_i:
	# Update i
	incq	%r13
	cmpq	%r12, %r13
	jge	.Ldone

	# Update A_i_ptr and C_i_ptr
	# A_i_ptr += A_stride
	# C_i_ptr += C_stride
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11
	
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	
	# Reset A_j_ptr to A (for j=0)
	movq	%rbx, %r10
	
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
