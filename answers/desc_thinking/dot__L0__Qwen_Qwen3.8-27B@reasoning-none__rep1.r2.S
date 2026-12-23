	.text
	.globl dot
	.type dot, @function

dot:
	# System V calling convention:
	# %rdi = n
	# %rsi = x (pointer to double array)
	# %rdx = y (pointer to double array)
	# Return value in %xmm0 (for double)

	# Save callee-saved registers we will use: %r12, %r13, %r14
	pushq   %r12
	pushq   %r13
	pushq   %r14

	movq    %rdi, %r12   # n
	movq    %rsi, %r13   # x
	movq    %rdx, %r14   # y

	# Initialize sum to 0.0
	# Use a local label and .quad for the constant 0.0
	lea     .Lzero, %rax
	movsd   (%rax), %xmm0

	# Loop: for i = 0; i < n; i++
	movq    $0, %rcx

.LoopStart:
	cmpq    %rcx, %r12
	jge     .LoopEnd

	# Load x[i] and y[i]
	# x[i] is at r13 + rcx*8
	# y[i] is at r14 + rcx*8

	movsd   (%r13, %rcx, 8), %xmm1
	movsd   (%r14, %rcx, 8), %xmm2

	# Multiply
	mulsd   %xmm2, %xmm1

	# Add to sum
	addsd   %xmm1, %xmm0

	# Increment i
	incq    %rcx

	jmp     .LoopStart

.LoopEnd:
	popq    %r14
	popq    %r13
	popq    %r12

	# Return in %xmm0
	ret

.Lzero:
	.quad   0.0

	.size dot, .-dot
