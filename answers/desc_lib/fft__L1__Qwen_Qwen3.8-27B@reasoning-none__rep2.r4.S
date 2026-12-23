	.text
	.globl fft
	.type fft, @function

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$8, %rsp		# align to 16 bytes

	# arguments:
	# rdi = n
	# rsi = tw
	# rdx = x
	# rcx = y

	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# tw
	movq	%rdx, %r13		# x
	movq	%rcx, %r12		# y

	cmpq	$1, %r15
	je	.Ln1

	movq	%r15, %rdx
	decq	%rdx			# n-1
	movq	%rdx, %rbx		# save n-1

	movq	%r15, %rdx
	shrq	$1, %rdx
	movq	%rdx, %r9		# n/2

	# k loop
	movq	$0, %r10		# k
.Lk_loop:
	cmpq	%r15, %r10
	je	.Lend_k

	# y_k = y + 16*k
	movq	%r10, %rax
	shlq	$4, %rax
	addq	%r12, %rax
	movq	%rax, %r8		# y_k_addr

	# initialize y[k] to 0
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r8)
	movsd	%xmm0, 8(%r8)

	# j loop
	movq	$0, %r11		# j
.Lj_loop:
	cmpq	%r15, %r11
	je	.Lend_j

	# m = (j*k) & (n-1)
	movq	%r11, %rax
	imulq	%r10, %rax
	andq	%rbx, %rax		# m

	# get w(m)
	cmpq	%r9, %rax
	jge	.Lw_neg

	# w = tw[m]
	shlq	$4, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1		# c = Re(w)
	movsd	8(%rax), %xmm2		# d = Im(w)
	jmp	.Lhave_w

.Lw_neg:
	# w = -tw[m - n/2]
	subq	%r9, %rax
	shlq	$4, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1		# c
	movsd	8(%rax), %xmm2		# d
	# negate c and d by XOR with sign mask
	movapd	.Lsignmask(%rip), %xmm3
	xorpd	%xmm3, %xmm1
	xorpd	%xmm3, %xmm2

.Lhave_w:
	# xmm1 = Re(w), xmm2 = Im(w)
	# Load x[j]
	movq	%r11, %rax
	shlq	$4, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm3		# a = Re(x[j])
	movsd	8(%rax), %xmm4		# b = Im(x[j])

	# Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
	# Save c and d
	movsd	%xmm1, %xmm5		# c
	movsd	%xmm2, %xmm6		# d

	# ac
	movsd	%xmm3, %xmm0
	mulsd	%xmm5, %xmm0		# xmm0 = a*c

	# bd
	movsd	%xmm4, %xmm7
	mulsd	%xmm6, %xmm7		# xmm7 = b*d

	# real = ac - bd
	subsd	%xmm7, %xmm0		# xmm0 = ac - bd

	# ad
	movsd	%xmm3, %xmm7
	mulsd	%xmm6, %xmm7		# xmm7 = a*d

	# bc
	movsd	%xmm4, %xmm1
	mulsd	%xmm5, %xmm1		# xmm1 = b*c

	# imag = ad + bc
	addsd	%xmm1, %xmm7		# xmm7 = ad + bc

	# Add to y[k]
	movsd	(%r8), %xmm0
	addsd	%xmm0, %xmm0		# Wait, need to add xmm0 (real part of product) to y_real
	# Let me redo:
	# y_real is at (%r8), y_imag at 8(%r8)
	# real part of product is in xmm0, imag in xmm7
	movsd	(%r8), %xmm5
	addsd	%xmm0, %xmm5		# xmm5 = y_real + real
	movsd	%xmm5, (%r8)

	movsd	8(%r8), %xmm5
	addsd	%xmm7, %xmm5		# xmm5 = y_imag + imag
	movsd	%xmm5, 8(%r8)

	addq	$1, %r11
	jmp	.Lj_loop

.Lend_j:
	addq	$1, %r10
	jmp	.Lk_loop

.Lend_k:
	addq	$8, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	movq	%rbp, %rsp
	popq	%rbp
	ret

.Ln1:
	movsd	(%r13), %xmm0
	movsd	%xmm0, (%r12)
	movsd	8(%r13), %xmm0
	movsd	%xmm0, 8(%r12)
	addq	$8, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size fft, .-fft

	.section .rodata
	.align 8
.Lsignmask:
	.quad	0x8000000000000000
	.size .Lsignmask, 8
