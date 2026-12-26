	.text
	.globl fft
	.type fft, @function

fft:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp

	movq	%rdi, %r14		# n
	movq	%rsi, %r15		# tw
	movq	%rdx, %r12		# x
	movq	%rcx, %r13		# y

	cmpq	$1, %r14
	je	.Ln1

	# Compute log2n = 63 - clzq(n)
	movq	%r14, %rax
	bsrq	%rax, %rax		# rax = clzq(n)
	movq	$63, %rcx
	subq	%rax, %rcx
	movq	%rcx, %r8		# r8 = log2n

	# Bit-reversal permutation: swap x[i] with x[rev(i)] in y
	movq	$0, %rbx		# i
	movq	%r14, %r9		# limit

.Lbr_test:
	cmpq	%r9, %rbx
	je	.Lbr_done

	# Compute rev of rbx (bit-reverse log2n bits)
	movq	%rbx, %rax
	movq	$0, %rcx
	movq	%r8, %rdx

.Lbr_bit_loop:
	decq	%rdx
	jl	.Lbr_bit_end
	shlq	$1, %rcx
	andq	$1, %rax
	orq	%rax, %rcx
	shrq	$1, %rax
	jmp	.Lbr_bit_loop
.Lbr_bit_end:

	# rcx = rev index
	movq	%rbx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %rax
	movq	%rcx, %rdx
	shlq	$3, %rdx
	lea	(%r13, %rdx), %rdx

	movsd	0(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	%xmm0, 0(%rdx)
	movsd	%xmm1, 8(%rdx)

	incq	%rbx
	jmp	.Lbr_test

.Lbr_done:

	# FFT stages
	movq	$2, %r10		# size

.Lstage:
	# tw_step = n/size
	movq	%r14, %rax
	movq	%r10, %rdx
	divq	%rdx
	movq	%rax, %r11		# r11 = tw_step

	# half = size/2
	movq	%r10, %rax
	shrq	$1, %rax
	movq	%rax, %r9		# r9 = half

	# k loop: k from 0 to n/size - 1, step = size
	movq	$0, %rbx
	movq	%r10, %rax
	movq	%rax, %rdx		# step = size

.Lk_loop:
	cmpq	%r14, %rbx
	jge	.Lnext_stage

	# j loop: j from 0 to half - 1
	movq	$0, %rcx
	movq	%r9, %rax		# half count

.Lj_loop:
	# tw_idx = rcx * r11
	movq	%rcx, %rax
	imulq	%r11, %rax
	shlq	$3, %rax
	lea	(%r15, %rax), %rax
	movsd	0(%rax), %xmm2		# wr
	movsd	8(%rax), %xmm3		# wi

	# a = rbx + rcx, b = a + half
	movq	%rbx, %r10
	addq	%rcx, %r10		# r10 = a
	movq	%r10, %rax
	addq	%r9, %rax		# rax = b

	# Load ya from y[a]
	movq	%r10, %rdx
	shlq	$3, %rdx
	lea	(%r13, %rdx), %rdx
	movsd	0(%rdx), %xmm0		# yar
	movsd	8(%rdx), %xmm1		# yai

	# Load yb from y[b]
	shlq	$3, %rax
	lea	(%r13, %rax), %rax
	movsd	0(%rax), %xmm4		# ybr
	movsd	8(%rax), %xmm5		# ybi

	# t = w * yb
	# t_r = wr*ybr - wi*ybi
	# t_i = wr*ybi + wi*ybr
	movsd	%xmm2, %xmm6		# xmm6 = wr
	mulsd	%xmm4, %xmm6		# xmm6 = wr*ybr
	movsd	%xmm3, %xmm7		# xmm7 = wi
	mulsd	%xmm5, %xmm7		# xmm7 = wi*ybi
	subsd	%xmm7, %xmm6		# xmm6 = t_r

	movsd	%xmm2, %xmm7		# xmm7 = wr
	mulsd	%xmm5, %xmm7		# xmm7 = wr*ybi
	movsd	%xmm3, %xmm2		# xmm2 = wi
	mulsd	%xmm4, %xmm2		# xmm2 = wi*ybr
	addsd	%xmm2, %xmm7		# xmm7 = t_i

	# yb = yb - t
	subsd	%xmm6, %xmm4		# xmm4 = ybr - t_r
	subsd	%xmm7, %xmm5		# xmm5 = ybi - t_i
	movsd	%xmm4, 0(%rax)
	movsd	%xmm5, 8(%rax)

	# ya = ya + t
	addsd	%xmm6, %xmm0		# xmm0 = yar + t_r
	addsd	%xmm7, %xmm1		# xmm1 = yai + t_i
	movsd	%xmm0, 0(%rdx)
	movsd	%xmm1, 8(%rdx)

	incq	%rcx
	cmpq	%r9, %rcx
	jl	.Lj_loop

	# Next k
	addq	%rdx, %rbx		# rbx += size
	jmp	.Lk_loop

.Lnext_stage:
	shlq	$1, %r10
	cmpq	%r14, %r10
	jne	.Lstage

.Lend:
	leaq	16(%rsp), %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.Ln1:
	movsd	0(%r12), %xmm0
	movsd	8(%r12), %xmm1
	movsd	%xmm0, 0(%r13)
	movsd	%xmm1, 8(%r13)
	leaq	16(%rsp), %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size fft, .-fft
