	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
# Uses r15 for y, r8 for bits, r9 for len, r14 for step.

fft:
	push	%rbx
	push	%r12
	push	%r14
	push	%r15

	mov	%rcx, %r15		# r15 = y

	# bits = ceil(log2(n))
	xor	%r8d, %r8d		# bits = 0
	mov	$1, %r9			# r9 = 1 << bits
.Lbits:
	cmp	%r9, %rdi
	jle	.Lbits_done		# stop when n <= (1 << bits)
	shl	$1, %r9
	inc	%r8
	jmp	.Lbits
.Lbits_done:

	# Bit-reversal permutation: y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]
	xor	%r10d, %r10d		# i = 0
.Lbr_i:
	cmp	%rdi, %r10
	jge	.Lbr_done
	xor	%r11d, %r11d		# r = 0
	xor	%r12d, %r12d		# b = 0
.Lbr_b:
	cmp	%r8, %r12
	jge	.Lbr_bdone
	mov	%r10, %rax
	mov	%r12, %rcx
	shr	%cl, %rax		# i >> b
	and	$1, %eax		# & 1
	mov	%r8, %rcx
	sub	%r12, %rcx
	dec	%rcx			# bits - 1 - b
	shl	%cl, %rax
	or	%rax, %r11		# r |= bit << (bits-1-b)
	inc	%r12
	jmp	.Lbr_b
.Lbr_bdone:
	mov	%r10, %rax
	shl	$4, %rax		# byte offset of x[i]
	movupd	(%rdx,%rax), %xmm0
	mov	%r11, %rax
	shl	$4, %rax		# byte offset of y[r]
	movupd	%xmm0, (%r15,%rax)
	inc	%r10
	jmp	.Lbr_i
.Lbr_done:

	# Iterative butterflies
	mov	%rdi, %r14
	shr	$1, %r14		# step = n / 2 (for len = 2)
	mov	$2, %r9			# len = 2
.Llen:
	cmp	%rdi, %r9
	jg	.Ldone
	mov	%r9, %r10
	shr	$1, %r10		# half = len / 2
	xor	%r11d, %r11d		# s = 0
.Ls:
	cmp	%rdi, %r11
	jge	.Lsdone
	xor	%r12d, %r12d		# j = 0
.Lj:
	cmp	%r10, %r12
	jge	.Ljdone

	# twiddle w = tw[j*step]
	mov	%r12, %rax
	imul	%r14, %rax		# j * step
	shl	$4, %rax		# byte offset
	movsd	(%rsi,%rax), %xmm0	# wr
	movsd	8(%rsi,%rax), %xmm1	# wi

	# rbx = byte offset of a = y + s+j
	lea	(%r11,%r12), %rbx
	shl	$4, %rbx
	# rcx = byte offset of b = a + half*16
	mov	%r10, %rcx
	shl	$4, %rcx
	lea	(%rbx,%rcx), %rcx

	movsd	(%r15,%rcx), %xmm2	# b0
	movsd	8(%r15,%rcx), %xmm3	# b1

	# tr = wr*b0 - wi*b1
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4		# xmm4 = tr

	# ti = wr*b1 + wi*b0
	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5		# xmm5 = ti

	movsd	(%r15,%rbx), %xmm6	# a0
	movsd	8(%r15,%rbx), %xmm7	# a1

	# b[0] = a0 - tr ; b[1] = a1 - ti
	movapd	%xmm6, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, (%r15,%rcx)
	movapd	%xmm7, %xmm8
	subsd	%xmm5, %xmm8
	movsd	%xmm8, 8(%r15,%rcx)

	# a[0] = a0 + tr ; a[1] = a1 + ti
	addsd	%xmm4, %xmm6
	movsd	%xmm6, (%r15,%rbx)
	addsd	%xmm5, %xmm7
	movsd	%xmm7, 8(%r15,%rbx)

	inc	%r12
	jmp	.Lj
.Ljdone:
	add	%r9, %r11		# s += len
	jmp	.Ls
.Lsdone:
	shl	$1, %r9			# len *= 2
	shr	$1, %r14		# step /= 2
	jmp	.Llen
.Ldone:

	pop	%r15
	pop	%r14
	pop	%r12
	pop	%rbx
	ret

	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
