	.file	"trmv.s"
	.text
	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	# Arguments:
	# rdi = n (long)
	# rsi = L (const double*)
	# rdx = x (const double*)
	# rcx = y (double*)

	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Set up persistent registers
	movq	%rdi, %r15		# n
	movq	%rsi, %r12		# L base
	movq	%rdx, %r13		# x base
	movq	%rcx, %r14		# y base

	# Check n
	cmpq	$0, %r15
	je	.Ltrmv_done

	# Outer loop: i = 0 to n-1
	movq	$0, %rbx		# rbx = i

.Ltrmv_outer:
	# Compute L_row_ptr = L + i * n * 8
	movq	%rbx, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	addq	%r12, %rax		# rax = L_row_ptr

	# m = i + 1
	lea	1(%rbx), %r8		# r8 = m

	# Initialize accumulator to 0.0
	vxorpd	%xmm0, %xmm0, %xmm0

	# Set up pointer to start of x (j=0)
	movq	%r13, %r11		# r11 = x_ptr

	# If m >= 4, do AVX blocks
	cmpq	$4, %r8
	jl	.Ltrmv_scalar_path

	# AVX path: q = m / 4, rem = m % 4
	movq	%r8, %r9
	shrq	$2, %r9		# r9 = q
	andq	$3, %r8		# r8 = rem (0-3)

	# r10 = L_row_ptr for AVX iteration
	movq	%rax, %r10		# r10 = current L row ptr

.Ltrmv_avx_loop:
	# Load 4 doubles from x (r11) and L (r10)
	vmovupd	(%r11), %ymm1
	vmovupd	(%r10), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1

	# Horizontal sum of ymm1
	# Low 128 bits: [p0, p1] in xmm1 (lower part of ymm1)
	# High 128 bits: [p2, p3]
	vextractf128	$1, %ymm1, %xmm2
	vhaddpd	%xmm1, %xmm1, %xmm1	# xmm1 = [p0+p1, p0+p1]
	vhaddpd	%xmm2, %xmm2, %xmm2	# xmm2 = [p2+p3, p2+p3]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [p0+p1+p2+p3, p0+p1+p2+p3]
	vaddpd	%xmm1, %xmm0, %xmm0

	# Advance pointers
	addq	$32, %r10
	addq	$32, %r11

	# Loop
	decq	%r9
	jg	.Ltrmv_avx_loop

	# Handle remainder (r8 elements, 0-3)
	jmp	.Ltrmv_handle_rem

.Ltrmv_scalar_path:
	# m < 4, so r8 = m, all scalar
	# r10 = L_row_ptr
	movq	%rax, %r10

.Ltrmv_handle_rem:
	# r8 = number of remaining scalar elements
	# r10 = current L ptr, r11 = current x ptr
.Ltrmv_scalar_loop:
	testq	%r8, %r8
	jz	.Ltrmv_store

	vmovsd	(%r10), %xmm1
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r10
	addq	$8, %r11
	decq	%r8
	jnz	.Ltrmv_scalar_loop

.Ltrmv_store:
	# Store to y[i]: y + i * 8
	movq	%rbx, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	vmovsd	%xmm0, (%rax)

	# Next iteration
	incq	%rbx
	cmpq	%r15, %rbx
	jl	.Ltrmv_outer

.Ltrmv_done:
	# Restore registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
