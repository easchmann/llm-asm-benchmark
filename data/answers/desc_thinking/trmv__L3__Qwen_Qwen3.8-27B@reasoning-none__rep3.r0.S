	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv,@function
trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx      # n
	movq	%rsi, %r12      # L
	movq	%rdx, %r13      # x
	movq	%rcx, %r14      # y

	# We'll process in blocks. Let's do a simple loop over rows.
	# For each row i from 0 to n-1:
	#   y[i] = sum_{j=0}^{i} L[i][j] * x[j]
	#
	# We can use SIMD to compute multiple partial sums at once.
	# Let's try to unroll by processing 4 columns at a time using AVX2 (4 doubles per 256-bit register).
	
	# But let's keep it simpler: use a scalar or basic SIMD approach.
	# Actually, let me think about a better SIMD strategy.
	#
	# For row i, we need dot product of L[i* n + 0 .. i* n + i] with x[0..i].
	#
	# Strategy: for each row i, iterate j from 0 to i, accumulating.
	# To use SIMD, we can process 4 j's at a time.
	
	# Let me use a straightforward approach with AVX2 for the inner loop.
	# For each row i:
	#   Initialize 4 accumulators (using ymm registers for 4 doubles each)
	#   Process j = 0 to i in chunks of 4
	
	movq	$0, %r15        # row counter i
	jmp	.Lrow_check

.Lrow_loop:
	# r15 = i (current row)
	# Compute pointer to L[i][0]
	movq	%r15, %rax
	imulq	%rbx, %rax       # rax = i * n
	lea	(%r12, %rax, 8), %r12  # Wait, this modifies r12. Let me use a temp.
	# Oops, I modified r12. Let me fix: save L base properly.
	
	# Let me restart with better register usage.
.Lrow_check:
	# r15 = i, compare with n (rbx)
	cmpq	%rbx, %r15
	jge	.Ldone

	# Start row i
	movq	%r15, %rax
	imulq	%rbx, %rax       # rax = i * n
	lea	(%r12, %rax, 8), %r8  # r8 = &L[i][0]
	# r13 = x base
	# We need to compute dot product of r8[0..i] with r13[0..i]
	# Use 4-way unrolled SIMD with ymm registers.
	
	# Initialize 4 accumulators
	vpxorq	%ymm0, %ymm0
	vpxorq	%ymm1, %ymm1
	vpxorq	%ymm2, %ymm2
	vpxorq	%ymm3, %ymm3
	
	# r8 points to L[i][0]
	# r13 points to x[0]
	# We process j = 0, 1, 2, ..., i
	# In chunks of 4.
	
	movq	$0, %r9            # j counter
.Linner_loop:
	cmpq	%r15, %r9
	jge	.Linner_done
	
	# Process 4 elements if possible, else handle tail
	movq	%r9, %rax
	leaq	%rax, %rax
	movq	%r15, %rdx
	subq	%r9, %rdx
	# remaining = r15 - r9 + 1  (number of elements from j to i inclusive)
	addq	$1, %rdx
	
	cmpq	$4, %rdx
	jl	.Linner_tail
	
	# Load 4 doubles from L: r8 + r9*8
	leaq	(%r8, %r9, 8), %rax
	vmovupd	(%rax), %ymm4
	# Load 4 doubles from x: r13 + r9*8
	leaq	(%r13, %r9, 8), %rdx
	vmovupd	(%rdx), %ymm5
	# Multiply
	vmulpd	%ymm5, %ymm4
	# Accumulate: we need to add ymm4 to the 4 accumulators element-wise? 
	# Wait, no. The 4 accumulators are meant to hold partial sums for different purposes?
	# Actually, I think I'm overcomplicating. Let me use a single ymm accumulator 
	# and do horizontal adds, or just use 4 separate scalar accumulators.
	
	# Let me rethink: for the dot product, I can use 4 ymm accumulators where
	# each holds one element of the running dot product? No, that doesn't help.
	# 
	# Better approach: use 4 ymm registers to accumulate 4 separate dot products 
	# for 4 different rows simultaneously! That's the right way.
	
	# Let me completely redesign: process 4 rows at a time.
	# For rows i, i+1, i+2, i+3, compute dot products in parallel.
	
	# This is getting complex. Let me just do a scalar implementation for correctness, 
	# then optimize if needed. Given the requirements, a clean scalar loop should work.
	
	# Actually, let me just do a simple double loop.
	
.Linner_done_simple:
	# For this row, compute sum = 0
	# for j = 0 to i: sum += L[i*n+j] * x[j]
	
	movq	%r15, %rax        # rax = i * n  (already computed)
	leaq	(%r12, %rax, 8), %r8  # r8 = &L[i][0]
	
	vxorpd	%xmm0, %xmm0     # accumulator = 0
	movq	$0, %r9            # j
	
.Lscalar_inner:
	cmpq	%r15, %r9
	jg	.Lscalar_inner_done
	leaq	(%r8, %r9, 8), %rax
	vmovsd	(%rax), %xmm1
	leaq	(%r13, %r9, 8), %rdx
	vmulsd	(%rdx), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_inner
	
.Lscalar_inner_done:
	leaq	(%r14, %r15, 8), %rax
	vmovsd	%xmm0, (%rax)
	
	incq	%r15
	jmp	.Lrow_check
	
.Ldone:
	popop	%r15
	poep	%r14
	poep	%r13
	poep	%r12
	poep	%rbx
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
