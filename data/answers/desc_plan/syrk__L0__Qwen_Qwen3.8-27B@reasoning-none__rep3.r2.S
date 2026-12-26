	.file	"syrk.S"
	.globl	syrk
	.type	syrk, @function

syrk:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Save callee-saved XMM registers
	vzeroupper	# Ensure no YMM state is left behind (optional, but good practice if using YMM)
	subq	$16, %rsp	# Stack alignment for VEX instructions
	movaps	%xmm13, (%rsp)
	movaps	%xmm14, 16(%rsp)
	movaps	%xmm15, 32(%rsp)
	movaps	%xmm12, 48(%rsp)

	# Map arguments to convenient registers
	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# m
	movq	%rdx, %r13		# C pointer
	movq	%rcx, %r12		# A pointer

	# Move alpha and beta into callee-saved registers
	vmovsd	%xmm0, %xmm15	# alpha
	vmovsd	%xmm1, %xmm14	# beta

	# Outer loop: i from 0 to n-1
	movq	$0, %r10			# i = 0
.Lloop_i:
	cmpq	%r15, %r10
	je	.Lend_i

	# Compute base pointers for row i
	# A_i = A + i * m
	# C_i = C + i * n
	movq	%r10, %rax
	imulq	%r14, %rax		# rax = i * m
	leaq	(%r12, %rax, 8), %rbx	# rbx = A_i pointer

	movq	%r10, %rax
	imulq	%r15, %rax		# rax = i * n
	leaq	(%r13, %rax, 8), %r8	# r8 = C_i pointer

	# Middle loop: j from 0 to i
	movq	$0, %r9			# j = 0
.Lloop_j:
	cmpq	%r10, %r9
	jg	.Lend_j

	# Compute A_j pointer
	# A_j = A + j * m
	movq	%r9, %rax
	imulq	%r14, %rax
	leaq	(%r12, %rax, 8), %r11	# r11 = A_j pointer

	# Compute C[i, j] address
	# C[i, j] is at C_i + j
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax	# rax = C[i, j] address

	# Initialize accumulator for dot product
	# We will compute sum = sum_{k=0}^{m-1} A[i,k] * A[j,k]
	vpxor	%ymm13, %ymm13		# Vector accumulator
	vpxor	%xmm12, %xmm12		# Scalar accumulator for remainder

	movq	%rbx, %rdi		# rdi = A_i pointer
	movq	%r11, %rsi		# rsi = A_j pointer
	movq	%r14, %rcx		# rcx = m

	# Vectorized dot product for chunks of 8
.Lvec_loop:
	cmpq	$8, %rcx
	jl	.Lscalar_loop_start
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm13, %ymm13
	addq	$64, %rdi
	addq	$64, %rsi
	subq	$8, %rcx
	jmp	.Lvec_loop

.Lscalar_loop_start:
	# Handle remaining m % 8
	jmp	.Lcheck_scalar_tail
.Lscalar_loop:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jg	.Lscalar_loop
.Lcheck_scalar_tail:
	cmpq	$0, %rcx
	jle	.Lreduce_dot

	# Reduce ymm13 to scalar
	# ymm13 contains 8 doubles. We need their sum.
	vextractf128	$1, %ymm13, %xmm2
	vaddpd	%xmm2, %xmm13, %xmm13
	vshufpd	$0x1, %xmm13, %xmm13, %xmm2
	vaddpd	%xmm2, %xmm13, %xmm13
	vextractf128	$1, %xmm13, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm13
	# xmm13 now holds the vector sum in its low 64 bits.

	# Add scalar remainder sum (xmm12)
	vaddsd	%xmm12, %xmm13, %xmm13

.Lreduce_dot:
	# xmm13 contains sum = sum_{k} A[i,k] * A[j,k]
	# Compute C[i,j] = C[i,j] * beta + alpha * sum

	# Load C[i,j]
	# rax already holds C[i,j] address from earlier
	vmovsd	(%rax), %xmm0		# Load C[i,j]

	# Multiply by beta
	# %xmm14 has beta
	vmulsd	%xmm14, %xmm0, %xmm0

	# Multiply sum by alpha
	# %xmm15 has alpha
	vmulsd	%xmm15, %xmm13, %xmm1	# xmm1 = alpha * sum

	# Add
	vaddsd	%xmm1, %xmm0, %xmm0

	# Store back
	vmovsd	%xmm0, (%rax)

	# End of j-loop body
	incl	%r9
	jmp	.Lloop_j

.Lend_j:
	# End of i-loop body
	incl	%r10
	jmp	.Lloop_i

.Lend_i:
	# Epilogue
	vzeroupper
	# Restore callee-saved XMM registers
	movaps	(%rsp), %xmm13
	movaps	16(%rsp), %xmm14
	movaps	32(%rsp), %xmm15
	movaps	48(%rsp), %xmm12
	addq	$16, %rsp

	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
