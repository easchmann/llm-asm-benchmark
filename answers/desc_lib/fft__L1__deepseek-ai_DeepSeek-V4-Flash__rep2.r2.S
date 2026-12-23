	.text
	.globl	fft
	.type	fft, @function

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	# Parameters:
	# rdi = n (long)
	# rsi = tw (const double *)
	# rdx = x (const double *)
	# rcx = y (double *)

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# tw pointer
	movq	%rdx, %r14		# x pointer
	movq	%rcx, %r15		# y pointer

	cmpl	$1, %r12d
	jne	.Lfft_not_one
	# n == 1: y[0] = x[0]
	movsd	(%r14), %xmm0
	movsd	8(%r14), %xmm1
	movsd	%xmm0, (%r15)
	movsd	%xmm1, 8(%r15)
	jmp	.Lfft_done

.Lfft_not_one:
	# --- Bit-reversal permutation of x into y ---
	movq	%r12, %r8		# n
	xorl	%r9d, %r9d		# j = 0
	xorl	%eax, %eax		# i = 0

.Lbitrev_loop:
	# Copy x[i] complex to y[j] complex
	movsd	(%r14, %rax, 8), %xmm0	# x[2i]
	movsd	8(%r14, %rax, 8), %xmm1	# x[2i+1]
	movsd	%xmm0, (%r15, %r9, 8)	# y[2j]
	movsd	%xmm1, 8(%r15, %r9, 8)	# y[2j+1]

	# Compute next bit-reversed j
	movq	%r8, %rcx		# n
	shrq	$1, %rcx		# n >> 1
	movq	%r9, %rdx		# j
.Lbitrev_next:
	testq	%rcx, %rdx
	jz	.Lbitrev_set
	xorq	%rcx, %rdx
	shrq	$1, %rcx
	jmp	.Lbitrev_next
.Lbitrev_set:
	orq	%rcx, %rdx
	movq	%rdx, %r9

	incq	%rax			# i++
	cmpq	%r12, %rax
	jl	.Lbitrev_loop

	# --- Cooley-Tukey FFT ---
	movq	$1, %r8			# size = 1
.Lfft_size_loop:
	shlq	$1, %r8			# size *= 2
	movq	%r8, %r9
	shrq	$1, %r9			# half = size/2
	movq	%r12, %rax
	xorq	%rdx, %rdx
	divq	%r8
	movq	%rax, %r11		# step = n / size

	# For each block
	xorq	%rcx, %rcx		# start = 0
.Lfft_block:
	# For each k in block
	xorq	%rbx, %rbx		# k = 0
.Lfft_inner:
	# w = tw[k * step]
	movq	%rbx, %rax
	imulq	%r11, %rax
	movsd	(%r13, %rax, 8), %xmm4	# wr
	movsd	8(%r13, %rax, 8), %xmm5	# wi

	# u = y[start + k]
	movq	%rcx, %rax
	addq	%rbx, %rax
	shlq	$1, %rax
	movsd	(%r15, %rax, 8), %xmm0	# ur
	movsd	8(%r15, %rax, 8), %xmm1	# ui

	# v = y[start + half + k]
	movq	%rcx, %rax
	addq	%r9, %rax
	addq	%rbx, %rax
	shlq	$1, %rax
	movsd	(%r15, %rax, 8), %xmm2	# vr
	movsd	8(%r15, %rax, 8), %xmm3	# vi

	# t = w * v = (wr + i*wi) * (vr + i*vi)
	# t_re = wr*vr - wi*vi
	# t_im = wr*vi + wi*vr
	movsd	%xmm4, %xmm6
	mulsd	%xmm2, %xmm6		# wr*vr
	movsd	%xmm5, %xmm7
	mulsd	%xmm3, %xmm7		# wi*vi
	subsd	%xmm7, %xmm6		# t_re

	movsd	%xmm4, %xmm7
	mulsd	%xmm3, %xmm7		# wr*vi
	movsd	%xmm5, %xmm8
	mulsd	%xmm2, %xmm8		# wi*vr
	addsd	%xmm8, %xmm7		# t_im

	# Save u values for later
	movsd	%xmm0, %xmm9		# ur
	movsd	%xmm1, %xmm10		# ui

	# y[start+k] = u + t
	movsd	%xmm9, %xmm0
	addsd	%xmm6, %xmm0		# ur + t_re
	movsd	%xmm10, %xmm1
	addsd	%xmm7, %xmm1		# ui + t_im

	movq	%rcx, %rax
	addq	%rbx, %rax
	shlq	$1, %rax
	movsd	%xmm0, (%r15, %rax, 8)
	movsd	%xmm1, 8(%r15, %rax, 8)

	# y[start+half+k] = u - t
	movsd	%xmm9, %xmm0
	subsd	%xmm6, %xmm0		# ur - t_re
	movsd	%xmm10, %xmm1
	subsd	%xmm7, %xmm1		# ui - t_im

	movq	%rcx, %rax
	addq	%r9, %rax
	addq	%rbx, %rax
	shlq	$1, %rax
	movsd	%xmm0, (%r15, %rax, 8)
	movsd	%xmm1, 8(%r15, %rax, 8)

	incq	%rbx
	cmpq	%r9, %rbx
	jl	.Lfft_inner

	# Next block
	addq	%r8, %rcx
	cmpq	%r12, %rcx
	jl	.Lfft_block

	# If size < n continue
	cmpq	%r12, %r8
	jl	.Lfft_size_loop

.Lfft_done:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	fft, .-fft
