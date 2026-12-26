	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use:
#   rbx = n, r12 = h = n/2, r13 = h-1
#   r8  = k, r9 = j, rax = j*k, rdi = byte offset temp
#   xmm7 = sign mask (-0.0 in both lanes)
#   xmm8 = acc real, xmm9 = acc imag

fft:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdi, %rbx		# rbx = n
	cmp	$1, %rbx
	jne	.Lgeneral

	# n == 1: y[0] = x[0]
	movsd	(%rdx), %xmm0
	movsd	%xmm0, (%rcx)
	movsd	8(%rdx), %xmm0
	movsd	%xmm0, 8(%rcx)
	jmp	.Lret

.Lgeneral:
	mov	%rbx, %r12
	shr	$1, %r12		# r12 = h = n/2
	lea	-1(%r12), %r13		# r13 = h - 1

	pcmpeqd	%xmm7, %xmm7
	psllq	$63, %xmm7		# sign-bit mask in both lanes

	xor	%r8d, %r8d		# k = 0
.Lkloop:
	xorpd	%xmm8, %xmm8
	xorpd	%xmm9, %xmm9
	xor	%r9d, %r9d		# j = 0

.Ljloop:
	mov	%r8, %rax
	imul	%r9, %rax		# rax = j*k

	# index = (j*k) mod h, sign = bit h of (j*k), since n is a power of 2
	mov	%rax, %rdi
	and	%r13, %rdi
	shl	$4, %rdi		# 16 bytes per complex number
	movsd	(%rsi, %rdi), %xmm0	# wr
	movsd	8(%rsi, %rdi), %xmm1	# wi
	test	%r12, %rax
	jz	.Lpos
	xorpd	%xmm7, %xmm0		# negate w
	xorpd	%xmm7, %xmm1
.Lpos:
	# x[j]
	mov	%r9, %rdi
	shl	$4, %rdi
	movsd	(%rdx, %rdi), %xmm2	# xr
	movsd	8(%rdx, %rdi), %xmm3	# xi

	# real += xr*wr - xi*wi
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4		# xr*wr
	movapd	%xmm3, %xmm5
	mulsd	%xmm1, %xmm5		# xi*wi
	subsd	%xmm5, %xmm4		# xr*wr - xi*wi
	addsd	%xmm4, %xmm8

	# imag += xr*wi + xi*wr
	movapd	%xmm2, %xmm4
	mulsd	%xmm1, %xmm4		# xr*wi
	mulsd	%xmm0, %xmm3		# xi*wr
	addsd	%xmm4, %xmm3		# xr*wi + xi*wr
	addsd	%xmm3, %xmm9

	inc	%r9
	cmp	%rbx, %r9
	jb	.Ljloop

	# y[k] = acc
	mov	%r8, %rdi
	shl	$4, %rdi
	movsd	%xmm8, (%rcx, %rdi)
	movsd	%xmm9, 8(%rcx, %rdi)

	inc	%r8
	cmp	%rbx, %r8
	jb	.Lkloop

.Lret:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
