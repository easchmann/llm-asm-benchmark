	.file	"fft.s"
	.text
	.globl	fft
	.type	fft, @function

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$16, %rsp

	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# tw
	movq	%rdx, %r13		# x
	movq	%rcx, %r12		# y

	# Check if n == 1
	cmpq	$1, %r15
	je	.Ln1

.Lmain:
	# half = n / 2
	movq	%r15, %rax
	shrq	$1, %rax
	movq	%rax, %r9		# r9 = half

	# k from 0 to n-1
	movq	$0, %r11		# k
.Lk_loop:
	# acc_re = 0, acc_im = 0
	movsd	0x2400(%rip), %xmm0	# placeholder, will use constant below
	# Actually, let's use a different approach
	movapd	%xmm0, %xmm0		# clear xmm0
	movapd	%xmm1, %xmm1		# clear xmm1

	movq	$0, %r10		# j
.Lj_loop:
	# p = (j * k) % n
	movq	%r10, %rax
	mulq	%r11		# rdx:rax = j * k
	movq	%r15, %rcx
	divq	%rcx		# rdx = p = (j*k) % n
	movq	%rdx, %r8		# p = r8

	# Determine tw index and sign
	cmpq	%r9, %r8		# if p >= half, use -tw[p-half]
	jb	.Lno_neg		# if p < half, no negation

	# p >= half: index = p - half, negate
	subq	%r9, %r8		# r8 = p - half
	shlq	$1, %r8		# r8 = 2 * (p - half)
	movsd	(%r14, %r8, 8), %xmm2		# tw_re
	movsd	8(%r14, %r8, 8), %xmm3		# tw_im
	# negate
	xorpd	%xmm2, %xmm2
	xorpd	%xmm3, %xmm3
	jmp	.Lload_x

.Lno_neg:
	# p < half: index = p
	shlq	$1, %r8		# r8 = 2 * p
	movsd	(%r14, %r8, 8), %xmm2		# tw_re
	movsd	8(%r14, %r8, 8), %xmm3		# tw_im

.Lload_x:
	# Load x[j]: real at 2*j, imag at 2*j+1
	movq	%r10, %r8
	shlq	$1, %r8		# r8 = 2*j
	movsd	(%r13, %r8, 8), %xmm4		# xj_re
	movsd	8(%r13, %r8, 8), %xmm5		# xj_im

	# Complex multiply: (xj_re + i*xj_im) * (tw_re + i*tw_im)
	# result_re = xj_re*tw_re - xj_im*tw_im
	# result_im = xj_re*tw_im + xj_im*tw_re

	movsd	%xmm4, %xmm6		# temp for xj_re
	mulsd	%xmm2, %xmm6		# xj_re * tw_re
	movsd	%xmm5, %xmm7		# temp for xj_im
	mulsd	%xmm3, %xmm7		# xj_im * tw_im
	movsd	%xmm7, %xmm8		# save xj_im*tw_im
	subsd	%xmm8, %xmm6		# result_re = xj_re*tw_re - xj_im*tw_im
	addsd	%xmm6, %xmm0		# acc_re += result_re

	# result_im = xj_re*tw_im + xj_im*tw_re
	movsd	%xmm4, %xmm6
	mulsd	%xmm3, %xmm6		# xj_re * tw_im
	movsd	%xmm5, %xmm7
	mulsd	%xmm2, %xmm7		# xj_im * tw_re
	addsd	%xmm7, %xmm6		# result_im = xj_re*tw_im + xj_im*tw_re
	addsd	%xmm6, %xmm1		# acc_im += result_im

	# Next j
	addq	$1, %r10
	cmpq	%r15, %r10
	jne	.Lj_loop

	# Store result to y[2*k] and y[2*k+1]
	movq	%r11, %r8
	shlq	$1, %r8		# r8 = 2*k
	movsd	%xmm0, 0(%r12, %r8, 8)
	movsd	%xmm1, 8(%r12, %r8, 8)

	# Next k
	addq	$1, %r11
	cmpq	%r15, %r11
	jne	.Lk_loop

	jmp	.Ldone

.Ln1:
	# n == 1: y[0] = x[0]
	movsd	0(%r13), %xmm0
	movsd	8(%r13), %xmm1
	movsd	%xmm0, 0(%r12)
	movsd	%xmm1, 8(%r12)
	jmp	.Ldone

.Ldone:
	addq	$16, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	fft, .-fft

	.section .note.GNU-stack,"",@progbits
