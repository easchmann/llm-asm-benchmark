	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register usage (general path):
#   rdi = n            rsi = tw          rdx = x (base)     rcx = y (output ptr)
#   r12 = h = n/2      r13 = h-1         rbx = n-1 (mask)
#   r15 = k            r14 = j           r8  = m = j*k mod n
#   r9  = x pointer for current j
#   xmm10/xmm11 = accumulator (re, im) for current k

fft:
	cmpq	$1, %rdi
	jne	.Lgeneral

	# n == 1: y[0] = x[0] * w(0), with w(0) = 1
	movsd	(%rdx), %xmm0
	movsd	8(%rdx), %xmm1
	movsd	%xmm0, (%rcx)
	movsd	%xmm1, 8(%rcx)
	ret

.Lgeneral:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	shrq	$1, %r12              # h = n/2 (n >= 2, so h >= 1)
	leaq	-1(%r12), %r13        # h-1 : index mask into tw
	movq	%rdi, %rbx
	subq	$1, %rbx              # n-1 : mask for m

	xorq	%r15, %r15            # k = 0
.Lkloop:
	cmpq	%rdi, %r15
	jge	.Lkdone

	xorpd	%xmm10, %xmm10        # acc_re = 0
	xorpd	%xmm11, %xmm11        # acc_im = 0
	xorq	%r8, %r8              # m = 0
	movq	%rdx, %r9             # x pointer = x
	xorq	%r14, %r14            # j = 0

.Ljloop:
	cmpq	%rdi, %r14
	jge	.Ljdone

	movsd	(%r9), %xmm0         # a = Re x[j]
	movsd	8(%r9), %xmm1        # b = Im x[j]

	movq	%r8, %rax
	andq	%r13, %rax            # idx = m & (h-1)
	shlq	$4, %rax              # byte offset (16 bytes per complex)
	movsd	(%rsi,%rax), %xmm2   # c = Re tw[idx]
	movsd	8(%rsi,%rax), %xmm3  # d = Im tw[idx]

	# (a + ib)(c + id) = (ac - bd) + i(ad + bc)
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4         # ac
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5         # bd
	subsd	%xmm5, %xmm4         # xmm4 = pr = ac - bd

	mulsd	%xmm3, %xmm0         # ad
	mulsd	%xmm2, %xmm1         # bc
	addsd	%xmm1, %xmm0         # xmm0 = pi = ad + bc

	# w(m) = -tw[idx] when bit h of m is set (m >= n/2)
	testq	%r8, %r12
	jnz	.Lneg
	addsd	%xmm4, %xmm10
	addsd	%xmm0, %xmm11
	jmp	.Lnext
.Lneg:
	subsd	%xmm4, %xmm10
	subsd	%xmm0, %xmm11

.Lnext:
	addq	%r15, %r8            # m += k
	andq	%rbx, %r8            # m &= n-1
	addq	$16, %r9             # next x[j]
	incq	%r14
	jmp	.Ljloop

.Ljdone:
	movsd	%xmm10, (%rcx)
	movsd	%xmm11, 8(%rcx)
	addq	$16, %rcx
	incq	%r15
	jmp	.Lkloop

.Lkdone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
