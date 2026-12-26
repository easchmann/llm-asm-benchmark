	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use after setup:
#   r12 = n, r13 = tw, r14 = x (bit-reversal) then half*16 (butterflies),
#   r15 = y, rbx = bits (bit-reversal) then len (butterflies),
#   rbp = i (bit-reversal) then s (butterflies), r9 = half (complex units),
#   r11 = twiddle stride in bytes (step*16), r10 = twiddle byte offset,
#   rdi = j

fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# tw
	movq	%rdx, %r14		# x
	movq	%rcx, %r15		# y

	# bits = smallest b with (1 << b) >= n
	xorl	%ebx, %ebx		# bits = 0
	movl	$1, %eax
bits_loop:
	cmpq	%r12, %rax
	jge	bits_done
	shlq	$1, %rax
	incq	%rbx
	jmp	bits_loop
bits_done:

	# Bit-reversal permutation: y[2r], y[2r+1] = x[2i], x[2i+1]
	xorl	%ebp, %ebp		# i = 0
rev_outer:
	cmpq	%r12, %rbp
	jge	rev_done
	xorl	%r8d, %r8d		# r = 0
	movq	%rbp, %r9		# t = i
	movq	%rbx, %r10		# counter = bits
	testq	%r10, %r10
	jz	rev_inner_done
rev_inner:
	shlq	$1, %r8
	movq	%r9, %rax
	andq	$1, %rax
	orq	%rax, %r8
	shrq	$1, %r9
	decq	%r10
	jnz	rev_inner
rev_inner_done:
	movq	%rbp, %rax
	shlq	$4, %rax
	movups	(%r14,%rax), %xmm0	# x[i] (re, im)
	movq	%r8, %rdx
	shlq	$4, %rdx
	movups	%xmm0, (%r15,%rdx)	# y[r] = x[i]
	incq	%rbp
	jmp	rev_outer
rev_done:

	# Butterfly stages: len = 2, 4, ..., n
	movq	$2, %rbx		# len
stage_loop:
	cmpq	%r12, %rbx
	jg	stages_done

	movq	%rbx, %r9
	shrq	$1, %r9			# half (complex units)
	movq	%r9, %r14
	shlq	$4, %r14		# half in bytes

	movq	%r12, %rax
	xorl	%edx, %edx
	divq	%rbx			# rax = step = n / len
	movq	%rax, %r11
	shlq	$4, %r11		# stride in bytes = step*16

	xorl	%ebp, %ebp		# s = 0
s_loop:
	cmpq	%r12, %rbp
	jge	s_done

	xorl	%edi, %edi		# j = 0
	xorl	%r10d, %r10d		# twiddle byte offset = 0
j_loop:
	cmpq	%r9, %rdi
	jge	j_done

	# rsi = &y[s+j], rdx = &y[s+j+half]
	movq	%rbp, %rax
	addq	%rdi, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %rsi
	leaq	(%rsi,%r14), %rdx

	movsd	(%r13,%r10), %xmm0	# wr
	movsd	8(%r13,%r10), %xmm1	# wi
	movsd	(%rdx), %xmm2		# b0
	movsd	8(%rdx), %xmm3		# b1

	# tr = wr*b0 - wi*b1
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4		# xmm4 = tr

	# ti = wr*b1 + wi*b0
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movapd	%xmm1, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6		# xmm6 = ti

	movsd	(%rsi), %xmm8		# a0
	movsd	8(%rsi), %xmm9		# a1

	# b = a - t
	movapd	%xmm8, %xmm10
	subsd	%xmm4, %xmm10
	movsd	%xmm10, (%rdx)
	movapd	%xmm9, %xmm11
	subsd	%xmm6, %xmm11
	movsd	%xmm11, 8(%rdx)

	# a = a + t
	addsd	%xmm4, %xmm8
	movsd	%xmm8, (%rsi)
	addsd	%xmm6, %xmm9
	movsd	%xmm9, 8(%rsi)

	incq	%rdi
	addq	%r11, %r10
	jmp	j_loop
j_done:
	addq	%rbx, %rbp		# s += len
	jmp	s_loop
s_done:
	shlq	$1, %rbx		# len *= 2
	jmp	stage_loop
stages_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
