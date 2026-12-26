	.text
	.globl	fft
	.type	fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
fft:
	cmp	$1, %rdi
	jne	.Lsetup
	# n == 1: y[0] = x[0]
	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	ret
.Lsetup:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# ---- bit-reversal copy: y[rev(j)] = x[j] ----
	xor	%r8d, %r8d		# r8  = j
	xor	%r9d, %r9d		# r9  = rev(j)
	mov	%rdi, %r10
	shr	%r10			# r10 = mask = n/2
	mov	%rdx, %r11		# r11 = walking pointer into x
.Lcopy:
	vmovupd	(%r11), %xmm0
	lea	(%r9,%r9), %rax		# 2*rev (complex is 16 bytes)
	vmovupd	%xmm0, (%rcx,%rax,8)
	add	$16, %r11
	mov	%r10, %rax		# incremental bit-reversal update
.Lrevupd:
	test	%r9, %rax
	jz	.Lrevflip
	xor	%rax, %r9
	shr	%rax
	jmp	.Lrevupd
.Lrevflip:
	xor	%rax, %r9
	inc	%r8
	cmp	%rdi, %r8
	jb	.Lcopy

	# ---- iterative radix-2 decimation-in-time butterflies ----
	mov	$2, %r12		# r12 = len (sub-transform size)
	mov	%rdi, %r14
	shr	%r14			# r14 = step = n/len (twiddle stride)
.Lstage:
	mov	%r12, %r13
	shr	%r13			# r13 = half = len/2
	mov	%r14, %r15
	shl	$4, %r15		# r15 = twiddle byte stride = 16*step
	xor	%r8d, %r8d		# r8 = i (block start)
.Lblock:
	xor	%r9d, %r9d		# r9 = j
	xor	%r10d, %r10d		# r10 = twiddle byte offset = 16*j*step
.Lfly:
	lea	(%r8,%r9), %rax		# rax = i+j
	lea	(%rax,%r13), %rbx	# rbx = i+j+half
	shl	$4, %rax
	shl	$4, %rbx
	vmovupd	(%rcx,%rbx), %xmm0	# b = y[i+j+half]
	vmovddup (%rsi,%r10), %xmm1	# [wr,wr]
	vmulpd	%xmm0, %xmm1, %xmm1	# [br*wr, bi*wr]
	vmovddup 8(%rsi,%r10), %xmm2	# [wi,wi]
	vshufpd	$1, %xmm0, %xmm0, %xmm3	# [bi,br]
	vmulpd	%xmm3, %xmm2, %xmm2	# [bi*wi, br*wi]
	vaddsubpd %xmm2, %xmm1, %xmm1	# v = b * w(j*step)
	vmovupd	(%rcx,%rax), %xmm4	# u = y[i+j]
	vaddpd	%xmm1, %xmm4, %xmm5	# u + v
	vsubpd	%xmm1, %xmm4, %xmm4	# u - v
	vmovupd	%xmm5, (%rcx,%rax)
	vmovupd	%xmm4, (%rcx,%rbx)
	add	%r15, %r10
	inc	%r9
	cmp	%r13, %r9
	jb	.Lfly
	add	%r12, %r8
	cmp	%rdi, %r8
	jb	.Lblock
	shl	%r12			# len *= 2
	shr	%r14			# step /= 2
	cmp	%rdi, %r12
	jbe	.Lstage

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
