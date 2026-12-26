	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y

fft:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	cmp	$1, %rdi
	jne	.Lbigger

	# n == 1: y[0] = x[0], y[1] = x[1]
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Ldone

.Lbigger:
	# ---- bit reversal permutation: y[rev(i)] = x[i] ----
	# r8 = i, r9 = rev(i), rdi = n
	xor	%r8, %r8		# i = 0
	xor	%r9, %r9		# rev = 0
	mov	%rdi, %r10		# n

.Lbrloop:
	# y[rev] = x[i]
	lea	(%rdx,%r8,8), %rax	# &x[2*i]  (i scaled: 16*i = 8*(2i))
	lea	(%rcx,%r9,8), %r11
	movupd	(%rax,%r8,8), %xmm0	# x + 16*i
	movupd	%xmm0, (%r11,%r9,8)	# y + 16*rev

	inc	%r8
	cmp	%r10, %r8
	jae	.Lbrdone

	# increment reversed counter: add 1 at the top bit, propagate down
	mov	%r10, %rax
	shr	$1, %rax		# mask = n/2
.Lbrcarry:
	test	%rax, %r9
	jz	.Lbrset
	xor	%rax, %r9		# clear this bit, carry on
	shr	$1, %rax
	jmp	.Lbrcarry
.Lbrset:
	or	%rax, %r9
	jmp	.Lbrloop

.Lbrdone:
	# ---- butterfly stages ----
	# r12 = h (half size, in complex elements), starts at 1
	# r13 = step = n/(2h), stride into tw in complex units
	mov	$1, %r12
	mov	%rdi, %r13
	shr	$1, %r13		# step = n/2

.Lstage:
	# h in r12, step in r13
	# rbx = i (block base, complex index)
	xor	%rbx, %rbx

	# byte stride through tw per j: 16*step
	mov	%r13, %r14
	shl	$4, %r14		# twstep bytes

	# byte offset between a and b: 16*h
	mov	%r12, %r15
	shl	$4, %r15		# hbytes

.Lblock:
	# pointers: rbp = &y[2*i] = y + 16*i
	mov	%rbx, %rbp
	shl	$4, %rbp
	add	%rcx, %rbp		# a pointer
	mov	%rsi, %r10		# w pointer = tw

	mov	%r12, %r11		# j counter = h

	# If h == 1, twiddle is tw[0] = 1 exactly; handle scalar-simple path.
	cmp	$1, %r12
	jne	.Lj_general

	# h == 1 special: w = 1
	movupd	(%rbp), %xmm0		# a
	movupd	16(%rbp), %xmm1		# b
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0
	subpd	%xmm1, %xmm2
	movupd	%xmm0, (%rbp)
	movupd	%xmm2, 16(%rbp)
	jmp	.Lblockend

.Lj_general:
	# Process two j at a time when at least 2 remain, using AVX (256-bit).
	cmp	$2, %r11
	jb	.Lj_scalar

.Lj_pair:
	# load w for j and j+1: w0 = (wr0,wi0) at r10, w1 at r10+twstep
	vmovupd	(%r10), %xmm3
	vmovupd	(%r10,%r14), %xmm4
	vinsertf128 $1, %xmm4, %ymm3, %ymm3	# ymm3 = [wr0,wi0,wr1,wi1]

	# a = y[2 complexes at rbp], b = y[2 complexes at rbp+hbytes]
	vmovupd	(%rbp), %ymm0			# a: [ar0,ai0,ar1,ai1]
	vmovupd	(%rbp,%r15), %ymm1		# b: [br0,bi0,br1,bi1]

	# t = w*b: real = wr*br - wi*bi ; imag = wr*bi + wi*br
	vmovddup %ymm3, %ymm5			# [wr0,wr0,wr1,wr1]
	vunpckhpd %ymm3, %ymm3, %ymm6		# [wi0,wi0,wi1,wi1]
	vmulpd	%ymm1, %ymm5, %ymm5		# wr*br, wr*bi
	vshufpd	$0x5, %ymm1, %ymm1, %ymm7	# [bi0,br0,bi1,br1]
	vmulpd	%ymm7, %ymm6, %ymm6		# wi*bi, wi*br
	vaddsubpd %ymm6, %ymm5, %ymm2		# [wr*br - wi*bi, wr*bi + wi*br]

	vaddpd	%ymm2, %ymm0, %ymm1
	vsubpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm1, (%rbp)
	vmovupd	%ymm0, (%rbp,%r15)

	add	$32, %rbp
	lea	(%r10,%r14,2), %r10
	sub	$2, %r11
	cmp	$2, %r11
	jae	.Lj_pair
	test	%r11, %r11
	jz	.Lblockend_v

.Lj_scalar:
	# single j
	movupd	(%r10), %xmm3		# w = (wr, wi)
	movupd	(%rbp), %xmm0		# a
	movupd	(%rbp,%r15), %xmm1	# b

	movapd	%xmm3, %xmm5
	unpcklpd %xmm5, %xmm5		# (wr, wr)
	movapd	%xmm3, %xmm6
	unpckhpd %xmm6, %xmm6		# (wi, wi)
	mulpd	%xmm1, %xmm5		# (wr*br, wr*bi)
	shufpd	$1, %xmm1, %xmm1	# (bi, br)
	mulpd	%xmm1, %xmm6		# (wi*bi, wi*br)
	addsubpd %xmm6, %xmm5		# (wr*br-wi*bi, wr*bi+wi*br)

	movapd	%xmm0, %xmm2
	addpd	%xmm5, %xmm0
	subpd	%xmm5, %xmm2
	movupd	%xmm0, (%rbp)
	movupd	%xmm2, (%rbp,%r15)

	add	$16, %rbp
	add	%r14, %r10
	dec	%r11
	jnz	.Lj_scalar
	jmp	.Lblockend

.Lblockend_v:
	vzeroupper

.Lblockend:
	# next block: i += 2*h
	lea	(%rbx,%r12,2), %rbx
	cmp	%rdi, %rbx
	jb	.Lblock

	# next stage: h *= 2, step /= 2
	shl	$1, %r12
	shr	$1, %r13
	cmp	%rdi, %r12
	jb	.Lstage

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
