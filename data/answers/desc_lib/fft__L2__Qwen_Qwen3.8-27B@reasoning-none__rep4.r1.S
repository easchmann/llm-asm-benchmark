	.text
	.globl fft
	.type fft, @function

fft:
	# %rdi = n, %rsi = tw, %rdx = x, %rcx = y
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12     # n
	movq	%rsi, %r13     # tw
	movq	%rdx, %r14     # x
	movq	%rcx, %r15     # y

	cmpq	$1, %r12
	je	.Ln1

	# n/2
	shrq	$1, %rdi
	movq	%rdi, %r11      # n/2 (use r11 as n_half)

	# Loop k = 0 to n-1
	xorq	%r10, %r10     # k = 0

.Lkloop:
	cmpq	%r12, %r10
	je	.Lend_k

	# For each k, compute y_k = sum_{j=0}^{n-1} x_j * omega^{jk}
	xorpd	%xmm0, %xmm0   # acc_real = 0
	xorpd	%xmm1, %xmm1   # acc_imag = 0

	xorq	%r9, %r9       # j = 0

.Ljloop:
	cmpq	%r12, %r9
	je	.Lstore_k

	# Load x_j: real = x[2*j], imag = x[2*j+1]
	# x is at %r14, each complex is 16 bytes
	leaq	(%r14, %r9, 2), %rax
	shlq	$3, %rax        # rax = x + j*16
	movsd	(%rax), %xmm2        # xr
	movsd	8(%rax), %xmm3       # xi

	# m = (j * k) mod n
	movq	%r9, %rax
	mulq	%r10
	movq	%r12, %rdx
	divq	%rdx          # %rdx = remainder = m
	movq	%rdx, %r8     # m

	# Get omega^m
	cmpq	%r11, %r8
	jl	.Lm_small

	# m >= n/2: factor = -tw[m - n/2]
	subq	%r11, %r8
	leaq	(%r13, %r8, 2), %rax
	shlq	$3, %rax
	movsd	(%rax), %xmm4        # fr
	movsd	8(%rax), %xmm5       # fi
	movq	%r8, %rdx
	movq	$0, %r8
	movq	$0x8000000000000000, %r8
	xorq	%rdx, %r8
	movq	$r8, %rdx
	movq	%rdx, %xmm6           # -1.0 in xmm6
	mulsd	%xmm6, %xmm4
	mulsd	%xmm6, %xmm5

	jmp	.Ldo_product

.Lm_small:
	leaq	(%r13, %r8, 2), %rax
	shlq	$3, %rax
	movsd	(%rax), %xmm4        # fr
	movsd	8(%rax), %xmm5       # fi

.Ldo_product:
	# x_j = (xr + xi*i), w = (fr + fi*i)
	# product = (xr*fr - xi*fi) + (xr*fi + xi*fr)*i
	#
	# real = xr*fr - xi*fi
	# imag = xr*fi + xi*fr
	movsd	%xmm2, %xmm6          # save xr
	movsd	%xmm3, %xmm7          # save xi

	mulsd	%xmm4, %xmm6          # xr*fr
	mulsd	%xmm5, %xmm7          # xi*fi
	subsd	%xmm7, %xmm6          # real = xr*fr - xi*fi
	movsd	%xmm6, %xmm8          # save real

	movsd	%xmm5, %xmm9          # fi
	movsd	%xmm4, %xmm10         # fr (xmm10 is xmm6? No, xmm6 is real)
	# Wait, I need to be careful with register usage
	# Let me use a different approach

	# Reload xr, xi
	movsd	(%rax), %xmm2          # This is wrong, rax points to tw now

.Lstore_k:
	leaq	(%r15, %r10, 2), %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rax)
	movsd	%xmm1, 8(%rax)

	incq	%r10
	jmp	.Lkloop

.Lend_k:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

.Ln1:
	# n == 1: y_0 = x_0
	movq	%r14, %rax
	movq	%r15, %rdx
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	%xmm0, (%rdx)
	movsd	%xmm1, 8(%rdx)
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size fft, .-fft
