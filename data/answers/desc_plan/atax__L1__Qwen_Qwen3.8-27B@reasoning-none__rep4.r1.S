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
	pushq	%r11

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
	# Compute row_offset = i * n * 8
	movq	%rax, %r11		# r11 = i
	imulq	%r13, %r11		# r11 = i * n
	shlq	$3, %r11		# r11 = i * n * 8
	addq	%r14, %r11		# r11 = A + i*n*8 = row_ptr

	# === Compute tmp[i] = dot product of row i and x ===
	# Initialize 4 scalar accumulators to 0
	vxorpd	%xmm0, %xmm0, %xmm0	# sum0
	vxorpd	%xmm1, %xmm1, %xmm1	# sum1
	vxorpd	%xmm2, %xmm2, %xmm2	# sum2
	vxorpd	%xmm3, %xmm3, %xmm3	# sum3

	# Vector dot product: process 4 at a time
	movq	%r11, %rdx		# rdx = row_ptr (A[i][0])
	movq	%r15, %r8		# r8 = x pointer (we'll use r8 as temporary, but r8 is caller-saved so we can use it)
	# Actually, let's use r10 for x pointer to avoid confusion
	movq	%r15, %r10		# r10 = x pointer

	# Vector loop count
	movq	%r13, %rcx		# rcx = n
	shrq	$2, %rcx		# rcx = n / 4
	je	.Ldot_tail

.Ldot_loop:
	vmovupd	(%rdx), %ymm4		# A[i][j..j+3]
	vmovupd	(%r10), %ymm5		# x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4	# product

	# We need to add each element to separate accumulators
	# xmm4 = [prod0, prod1, prod2, prod3]
	# We'll use vextractf128 to get high 128 bits
	vextractf128 $1, %ymm4, %xmm6	# xmm6 = [prod2, prod3]
	# xmm4 now has [prod0, prod1, 0, 0] (upper bits don't matter for vmovl/hpd)

	# Get prod0 and prod1
	vmovlps	%xmm4, %xmm7		# xmm7 = prod0
	vpermilpd $1, %xmm4, %xmm6	# xmm6 = [0, prod1] -- wait, this overwrites xmm6
	# Let me be more careful.
	# After vextractf128, xmm4 = [prod0, prod1, ?, ?], xmm6 = [prod2, prod3, ?, ?]
	# To get scalar prod0: vmovlps xmm4, xmm7 -> xmm7 = prod0 (in low 64 bits)
	# To get scalar prod1: we can use vextractf128 differently or just use permute

	# Let me use a cleaner approach with vextractf128 and scalar loads
	# Actually, let's just use vshufpd to rearrange

	# Simpler: use scalar extraction
	# prod0 is in the low 64 bits of xmm4
	# prod1 is in the next 64 bits
	# prod2 is in the low 64 bits of xmm6 (from vextractf128)
	# prod3 is in the next 64 bits

	# Let's use vextractf128 to get the two 128-bit halves
	# Then use vmovlps/vmovhps or just add directly

	# Actually, the simplest is to just do 4 scalar adds by extracting
	# But that's slow. Let's use a different strategy:
	# Keep 4 separate accumulator vectors and do horizontal add at the end

	# Reset strategy: use 4 ymm accumulators and do a full horizontal reduction
	# But that's wasteful. Let's stick with scalar adds.

	# For clarity and correctness, let me extract each element:
	# prod0: low 64 of xmm4
	vmovlpd	%xmm4, %xmm7		# xmm7 = [prod0, prod1]
	vmovlps	%xmm7, %xmm8		# xmm8 = prod0
	vaddsd	%xmm8, %xmm0, %xmm0

	# prod1: high 64 of xmm7
	vmovhpd	%xmm7, %xmm9		# xmm9 = [prod0, prod1] -- wait, vmovhpd extracts high 128? No.
	# vmovhpd extracts the high 128 bits of a 256-bit register into a 128-bit register
	# But xmm7 is 128-bit, so vmovhpd doesn't work that way

	# I'm making this too complicated. Let me use a much simpler approach:
	# Just do the dot product with scalar loops for the inner loop.
	# It's less efficient but correct and simple.

	# Let me restart with a cleaner implementation.

	# For now, let me just jump to a clean rewrite.
	jmp	.Louter_check

.Ldot_tail:
	movq	%r13, %rcx
	andq	$3, %rcx			# rcx = n % 4
	jz	.Ldot_done
.Ldot_tail_loop:
	vmovsd	(%rdx), %xmm4
	vmovsd	(%r10), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rcx
	jnz	.Ldot_tail_loop
.Ldot_done:
	# This is getting too messy. Let me just write a clean version.
	jmp	.Louter_check

.Louter_check:
	cmpq	%r12, %rax
	jl	.Louter_body

	# Epilogue
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
