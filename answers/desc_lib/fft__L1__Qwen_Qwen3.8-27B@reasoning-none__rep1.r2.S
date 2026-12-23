	.text
	.globl fft
	.type fft, @function

fft:
	# Arguments:
	#   %rdi = n
	#   %rsi = tw
	#   %rdx = x
	#   %rcx = y

	movq	%rdi, %rax
	cmpq	$1, %rax
	je	.fft_n1

	# General case: n >= 2
	# We'll implement a naive O(n^2) DFT.
	# w(m) = tw[m] for m < n/2, -tw[m-n/2] for m >= n/2
	# y[k] = sum_{j=0}^{n-1} x[j] * w((j*k) mod n)

	# Allocate w[] on stack: n complex numbers = n*16 bytes
	pushq	%rbp
	movq	%rsp, %rbp
	andq	$-32, %rsp
	movq	%rax, %r8
	salq	$4, %r8           # r8 = n * 16
	subq	%r8, %rsp
	movq	%rsp, %r10        # r10 = w

	movq	%rax, %r11        # r11 = n
	srq	$1, %r11          # r11 = n/2

	# Fill w[]:
	# For m = 0 to n-1:
	#   if m < n/2: w[m] = tw[m]
	#   else: w[m] = -tw[m - n/2]
	movq	$0, %r12
	jmp	.w_fill_check

.w_fill_next:
	cmpq	%r11, %r12
	jge	.w_fill_neg
	# w[m] = tw[m]
	leaq	(,%r12,16), %r13
	movsd	(%rsi,%r13), %xmm0
	movsd	8(%rsi,%r13), %xmm1
	movsd	%xmm0, (%r10,%r13)
	movsd	%xmm1, 8(%r10,%r13)
	jmp	.w_fill_done
.w_fill_neg:
	# w[m] = -tw[m - n/2]
	subq	%r11, %r12
	leaq	(,%r12,16), %r13
	movsd	(%rsi,%r13), %xmm0
	movsd	8(%rsi,%r13), %xmm1
	# Negate by XOR with sign bit mask
	# 0x8000000000000000
	movq	$0x8000000000000000, %rdi
	movq	%rdi, %xmm2
	xorpd	%xmm2, %xmm0
	xorpd	%xmm2, %xmm1
	movsd	%xmm0, (%r10,%r13)
	movsd	%xmm1, 8(%r10,%r13)
.w_fill_done:
	addq	$1, %r12
.w_fill_check:
	cmpq	%r11, %r12
	jl	.w_fill_next

	# Now compute y[k] for each k
	movq	%r11, %r15        # r15 = n
	movq	$0, %r14          # r14 = k
	jmp	.fft_k_check

.fft_k_next:
	# Initialize accumulator
	movsd	$0.0, %xmm0     # yre
	movsd	$0.0, %xmm1     # yim

	movq	$0, %r12         # j = 0
	jmp	.fft_j_check

.fft_j_next:
	# m = (j * k) mod n = (j * k) & (n - 1)
	movq	%r12, %r13
	imulq	%r14, %r13
	leaq	-1(%r15), %r16
	andq	%r16, %r13        # r13 = m

	# Load x[j]
	leaq	(,%r12,16), %r17
	movsd	(%rdx,%r17), %xmm2       # xre
	movsd	8(%rdx,%r17), %xmm3      # xim

	# Load w[m]
	leaq	(,%r13,16), %r18
	movsd	(%r10,%r18), %xmm4       # wre
	movsd	8(%r10,%r18), %xmm5      # wim

	# Complex multiply: (xre + i*xim) * (wre + i*wim)
	# real = xre*wre - xim*wim
	# imag = xre*wim + xim*wre
	movapd	%xmm2, %xmm6
	mulsd	%xmm5, %xmm6         # xmm6 = xre * wim
	movapd	%xmm3, %xmm7
	mulsd	%xmm4, %xmm7         # xmm7 = xim * wre
	movapd	%xmm2, %xmm8
	mulsd	%xmm4, %xmm8         # xmm8 = xre * wre
	movapd	%xmm3, %xmm9
	mulsd	%xmm5, %xmm9         # xmm9 = xim * wim
	subsd	%xmm9, %xmm8         # xmm8 = real
	addsd	%xmm7, %xmm6         # xmm6 = imag

	addsd	%xmm8, %xmm0         # yre += real
	addsd	%xmm6, %xmm1         # yim += imag

	addq	$1, %r12
	.fft_j_check:
	cmpq	%r15, %r12
	jl	.fft_j_next

	# Store y[k]
	leaq	(,%r14,16), %r17
	movsd	%xmm0, (%rcx,%r17)
	movsd	%xmm1, 8(%rcx,%r17)

	addq	$1, %r14
	.fft_k_check:
	cmpq	%r15, %r14
	jl	.fft_k_next

	# Clean up stack
	leaveq
	retq

.fft_n1:
	# n == 1: y[0] = x[0]
	movsd	(%rdx), %xmm0
	movsd	8(%rdx), %xmm1
	movsd	%xmm0, (%rcx)
	movsd	%xmm1, 8(%rcx)
	retq

	.size fft, .-fft
