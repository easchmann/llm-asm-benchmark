	.text
	.globl fft
	.type fft, @function

fft:
	# Arguments (System V, x86-64 Linux):
	# %rdi = n
	# %rsi = tw
	# %rdx = x
	# %rcx = y

	# If n == 1, copy x[0] to y[0]
	cmpq	$1, %rdi
	je	.Lcopy_one

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = n
	movq	%rcx, %r12		# r12 = data base (y, which we'll do in-place FFT on)
	movq	%rsi, %r13		# r13 = tw base
	movq	%rcx, %r15		# r15 = y (for copy destination)

	# Step 1: Copy x to y
	movq	%rdx, %rax		# rax = x (source)
	movq	%r14, %rcx
	salq	$1, %rcx		# rcx = 2*n (number of doubles)
	cmpq	$0, %rcx
	je	.Lcopy_done
.Lcopy_loop:
	movapd	(%rax), %xmm0
	addq	$8, %rax
	movapd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rcx
	jne	.Lcopy_loop
.Lcopy_done:

	# Step 2: Bit-reversal permutation on y
	# Compute logn = log2(n)
	movq	%r14, %rax
	bsrq	%rax, %rax		# rax = log2(n) since n is power of 2
	movq	%rax, %rbx		# rbx = logn

	xorq	%r11, %r11		# r11 = i = 0
.Lbr_loop:
	cmpq	%r14, %r11
	jge	.Lbr_done
	# Compute j = bit_reverse(i, logn)
	movq	%r11, %rax
	movq	%rbx, %rcx		# rcx = logn
	xorl	%edx, %edx		# edx = 0
.Lbr_rev:
	testq	%rcx, %rcx
	je	.Lbr_rev_done
	movq	%rax, %r8
	andq	$1, %r8
	shlq	$1, %rdx
	orq	%r8, %rdx
	shrq	$1, %rax
	decq	%rcx
	jmp	.Lbr_rev
.Lbr_rev_done:
	movq	%rdx, %r10		# r10 = j = bit_reverse(i)
	cmpq	%r10, %r11
	jge	.Lbr_next
	# Swap complex numbers at i and j
	# offset = 16 * index
	leaq	(%r12, %r11, 8*2), %r8
	leaq	(%r12, %r10, 8*2), %r9
	movupd	(%r8), %xmm0
	movupd	(%r9), %xmm1
	movupd	%xmm0, (%r9)
	movupd	%xmm1, (%r8)
.Lbr_next:
	incq	%r11
	jmp	.Lbr_loop
.Lbr_done:

	# Step 3: Iterative butterfly stages
	# stage = 2, 4, 8, ..., n
	movq	$2, %rbx		# rbx = stage
.Lstage_loop:
	# s = stage / 2
	movq	%rbx, %r10
	sarq	$1, %r10		# r10 = s

	# twiddle_stride = n / stage
	movq	%r14, %rax
	divq	%rbx		# rax = n/stage
	movq	%rax, %r9		# r9 = twiddle_stride

	# j loop: j = 0, stage, 2*stage, ...
	xorq	%r11, %r11		# r11 = j = 0
.Lj_loop:
	cmpq	%r14, %r11
	jge	.Lnext_stage
	# k loop: k = 0 to s-1
	xorq	%rax, %rax		# rax = k = 0
.Lk_loop:
	cmpq	%r10, %rax
	jge	.Lnext_j
	# u = data[j+k], v = data[j+k+s] * tw[k * twiddle_stride]
	# Compute addresses
	# u at offset 16*(j+k) from r12
	# v at offset 16*(j+k+s) from r12
	# tw at offset 16*(k*twiddle_stride) from r13

	# Compute byte offset for j
	movq	%r11, %r8
	salq	$4, %r8		# r8 = 16*j
	# Offset for k
	movq	%rax, %rcx
	salq	$4, %rcx		# rcx = 16*k
	# u offset = 16*j + 16*k
	addq	%r8, %rcx		# rcx = 16*(j+k)
	# v offset = 16*(j+k+s)
	movq	%r10, %rdx
	salq	$4, %rdx		# rdx = 16*s
	addq	%rdx, %rcx		# rdx was 16*s, now rcx = 16*(j+k+s)
	movq	%rcx, %rdx		# rdx = 16*(j+k+s)

	# tw index = k * twiddle_stride
	movq	%rax, %r8
	imulq	%r9, %r8		# r8 = k * twiddle_stride
	salq	$4, %r8		# r8 = 16*(k*twiddle_stride)

	# Load u, v, tw
	leaq	(%r12, %rcx), %r9
	leaq	(%r12, %rdx), %r10
	leaq	(%r13, %r8), %rax

	movapd	(%r9), %xmm0		# xmm0 = u
	movapd	(%r10), %xmm1		# xmm1 = v
	movapd	(%rax), %xmm2		# xmm2 = tw

	# Complex multiply: v * tw
	# v = [v_re, v_im], tw = [tw_re, tw_im]
	# p1 = v * tw (elementwise) = [v_re*tw_re, v_im*tw_im]
	movapd	%xmm1, %xmm3
	mulpd	%xmm2, %xmm3		# xmm3 = [v_re*tw_re, v_im*tw_im]

	# tw_swapped = [tw_im, tw_re]
	movapd	%xmm2, %xmm4
	shufpd	$1, %xmm4, %xmm4	# xmm4 = [tw_im, tw_re]

	# p2 = v * tw_swapped = [v_re*tw_im, v_im*tw_re]
	movapd	%xmm1, %xmm5
	mulpd	%xmm4, %xmm5		# xmm5 = [v_re*tw_im, v_im*tw_re]

	# diff = [p1[0]-p1[1], p1[1]-p1[0]]
	movapd	%xmm3, %xmm6
	shufpd	$1, %xmm6, %xmm6	# xmm6 = [p1[1], p1[0]]
	subpd	%xmm6, %xmm3		# xmm3 = [v_re*tw_re - v_im*tw_im, v_im*tw_im - v_re*tw_re]

	# sum = [p2[0]+p2[1], p2[1]+p2[0]]
	movapd	%xmm5, %xmm7
	shufpd	$1, %xmm7, %xmm7	# xmm7 = [p2[1], p2[0]]
	addpd	%xmm7, %xmm5		# xmm5 = [v_re*tw_im + v_im*tw_re, v_im*tw_re + v_re*tw_im]

	# Pack [xmm3[0], xmm5[0]] = [real(v*tw), imag(v*tw)]
	# shufpd $1, %xmm5, %xmm3:
	#   element 0: (1 & 3) = 1 -> xmm5[1] = imag (same as xmm5[0])
	#   element 1: (1 >> 2) & 3 = 0 -> xmm3[0] = real
	#   result = [imag, real]
	shufpd	$1, %xmm5, %xmm3	# xmm3 = [imag, real]
	# shufpd $1, %xmm3, %xmm3:
	#   element 0: 1 -> xmm3[1] = real
	#   element 1: 0 -> xmm3[0] = imag
	#   result = [real, imag]
	shufpd	$1, %xmm3, %xmm3	# xmm3 = [real, imag] = v*tw

	# Now compute u + v*tw and u - v*tw
	# xmm0 = u, xmm3 = v*tw
	movapd	%xmm0, %xmm4		# save u
	subpd	%xmm3, %xmm4		# xmm4 = u - v*tw
	addpd	%xmm3, %xmm0		# xmm0 = u + v*tw

	# Store
	movapd	%xmm0, (%r9)		# data[j+k] = u + v*tw
	movapd	%xmm4, (%r10)		# data[j+k+s] = u - v*tw

	incq	%rax
	jmp	.Lk_loop
.Lnext_j:
	addq	%rbx, %r11		# j += stage
	jmp	.Lj_loop
.Lnext_stage:
	shlq	$1, %rbx		# stage *= 2
	cmpq	%r14, %rbx
	jne	.Lstage_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.Lcopy_one:
	movapd	(%rdx), %xmm0
	movapd	%xmm0, (%rcx)
	ret

	.size fft, .-fft
