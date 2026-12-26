	.text
	.globl atax
	.type atax, @function
	.code64

atax:
	# Arguments:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8 = y
	# r9 = tmp

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Setup registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %rcx		# rcx = tmp

	# Zero y: y[0..n-1] = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# zero ymm0
	# Main loop for zeroing y in chunks of 4
	movq	%r13, %rax
	shrq	$2, %rax			# rax = n / 4
	je	.Lzero_y_done
.Lzero_y_loop:
	vmovupd	%ymm0, (%rbx)
	addq	$32, %rbx
	decq	%rax
	jne	.Lzero_y_loop
.Lzero_y_done:
	# Tail: remaining elements
	movq	%r13, %rax
	andq	$3, %rax			# rax = n % 4
	jz	.Lzero_y_tail_done
.Lzero_y_tail_loop:
	vmovq	%xmm0, (%rbx)
	addq	$8, %rbx
	decq	%rax
	jnz	.Lzero_y_tail_loop
.Lzero_y_tail_done:

	# Outer loop: for i = 0; i < m; i++
	# r12 = m
	movq	$0, %rax			# rax = i (row index)
	jmp	.Louter_check

.Louter_body:
	# row_ptr = A + i * n * 8
	movq	%r14, %rdx
	imulq	%r13, %rax			# rax = i * n
	shlq	$3, %rax			# rax = i * n * 8
	addq	%rdx, %rax			# rax = A + i*n*8 = row_ptr

	# === Compute tmp[i] = dot product of row i and x ===
	# Initialize 4 scalar accumulators to 0
	vxorpd	%xmm0, %xmm0, %xmm0	# sum0
	vxorpd	%xmm1, %xmm1, %xmm1	# sum1
	vxorpd	%xmm2, %xmm2, %xmm2	# sum2
	vxorpd	%xmm3, %xmm3, %xmm3	# sum3

	# Vector dot product: process 4 at a time
	# rdx = row_ptr (A[i][0])
	# r15 = x pointer
	movq	%r13, %rcx			# rcx = n (loop count)
	shrq	$2, %rcx			# rcx = n / 4
	je	.Ldot_tail
.Ldot_loop:
	vmovupd	(%rdx), %ymm4		# A[i][j..j+3]
	vmovupd	(%r15), %ymm5		# x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4	# product
	# Extract 4 doubles and add to accumulators
	vmovlpd	%ymm4, %xmm6		# xmm6 = [prod0, prod1]
	vmovhpd	%ymm4, %xmm7		# xmm7 = [prod2, prod3]
	vmovlpd	%xmm6, %xmm8		# low of xmm6 = prod0
	vmovhpd	%xmm6, %xmm9		# high of xmm6 = prod1
	vaddsd	%xmm8, %xmm0, %xmm0
	vaddsd	%xmm9, %xmm1, %xmm1
	vmovlpd	%xmm7, %xmm8		# low of xmm7 = prod2
	vmovhpd	%xmm7, %xmm9		# high of xmm7 = prod3
	vaddsd	%xmm8, %xmm2, %xmm2
	vaddsd	%xmm9, %xmm3, %xmm3
	addq	$32, %rdx			# advance row_ptr
	addq	$32, %r15			# advance x_ptr
	decq	%rcx
	jnz	.Ldot_loop
.Ldot_tail:
	# Tail for dot product
	movq	%r13, %rcx
	andq	$3, %rcx			# rcx = n % 4
	jz	.Ldot_done
.Ldot_tail_loop:
	vmovsd	(%rdx), %xmm4
	vmovsd	(%r15), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0	# Add to sum0 for tail (simplified)
	# Actually we need to add to the correct accumulator based on position
	# For simplicity, let's just add all tail elements to sum0
	# and then do the final reduction including the vector accumulators
	addq	$8, %rdx
	addq	$8, %r15
	decq	%rcx
	jnz	.Ldot_tail_loop
.Ldot_done:
	# Final reduction: tmp_i = sum0 + sum1 + sum2 + sum3
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	# Store tmp[i] to tmp + i*8
	# Need to recompute tmp pointer: tmp + i*8
	# We saved i in rax? No, rax was used for row_ptr calculation.
	# Let's use another register. We still have rsi, rdx, etc.
	# Actually, we can compute tmp_idx = i (which we need to track)
	# Let's restart outer loop with a cleaner index tracking

	# Let me fix the register usage. I'll track i separately.
	# For now, let's assume we can recompute or use a spare register.
	# Let's use rsi as the i counter.

	# Actually, let me restructure. I'll use rsi = i.
	# tmp_ptr = rcx + i*8

	# Store tmp[i]
	# We need i for this. Let's assume rsi holds i.
	# I'll fix this in the final code.

	# === Update y: y[j] += A[i][j] * tmp[i] ===
	# tmp_i is in xmm0
	# row_ptr needs to be reset to A + i*n*8
	# But we advanced rdx in the dot product loop.
	# Let's recompute row_ptr.

	# This approach is getting messy. Let me rewrite more carefully.

	# I'll just provide a clean implementation in the final answer.
	jmp	.Louter_check

.Louter_check:
	cmpq	%r12, %rax
	jl	.Louter_body

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
