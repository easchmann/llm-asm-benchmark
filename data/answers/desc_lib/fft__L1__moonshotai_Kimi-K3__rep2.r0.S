	.text
	.globl	fft
	.type	fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Radix-2 decimation-in-frequency FFT (input copied natural to y,
# output left bit-reversed, then fixed by an in-place bit-reversal swap).
# Twiddle index e = j*step is always < n/2, so only tw[e] is ever loaded.
fft:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = tw
	mov	%rdx, %r14		# r14 = x
	mov	%rcx, %r15		# r15 = y
	movupd	.LCneglo(%rip), %xmm15	# mask: negate low double only

	# copy x -> y (n complex = 16*n bytes), one complex per iteration
	mov	%r14, %rsi		# src = x
	mov	%r15, %rdi		# dst = y
	mov	%r12, %rcx		# count = n complexes
1:
	movupd	(%rsi), %xmm0
	movupd	%xmm0, (%rdi)
	add	$16, %rsi
	add	$16, %rdi
	dec	%rcx
	jnz	1b

	# -------- DIF stages --------
	mov	%r12, %r8		# r8  = size (current sub-DFT length)
	mov	$1, %r10		# r10 = step = n/size
.Lstage:
	cmp	$2, %r8
	jb	.Lstages_done
	mov	%r8, %r9
	shr	$1, %r9			# r9  = half = size/2
	mov	%r9, %rbx
	shl	$4, %rbx		# rbx = 16*half  (offset to second element)
	mov	%r8, %rdi
	shl	$4, %rdi		# rdi = 16*size  (block stride)
	mov	%r10, %r11
	shl	$4, %r11		# r11 = 16*step  (twiddle stride)
	mov	%r13, %rsi		# rsi = tw pointer for this stage
	mov	%r15, %r14		# r14 = &y[j] for block 0 (advances by 16)
	mov	%r9, %rcx		# rcx = j counter (half iterations)
.Ljloop:
	movupd	(%rsi), %xmm4		# (wr, wi) = tw[j*step]
	movapd	%xmm4, %xmm5
	unpcklpd %xmm5, %xmm5		# xmm5 = (wr, wr)
	movapd	%xmm4, %xmm6
	unpckhpd %xmm6, %xmm6		# xmm6 = (wi, wi)
	mov	%r14, %rax		# rax = &y[b + j]
	mov	%r10, %rdx		# rdx = block count = step
.Lbloop:
	movupd	(%rax), %xmm0		# a = y[p]
	movupd	(%rax,%rbx), %xmm1	# b = y[p+half]
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm2		# sum = a + b
	movupd	%xmm2, (%rax)		# y[p] = sum
	movapd	%xmm0, %xmm3
	subpd	%xmm1, %xmm3		# d = a - b = (dr, di)
	movapd	%xmm3, %xmm4
	mulpd	%xmm5, %xmm4		# P = (dr*wr,      di*wr)
	shufpd	$1, %xmm3, %xmm3	# d swapped  = (di, dr)
	mulpd	%xmm6, %xmm3		# Q = (di*wi,      dr*wi)
	xorpd	%xmm15, %xmm3		#   = (-di*wi,     dr*wi)
	addpd	%xmm3, %xmm4		# t = (dr*wr-di*wi, di*wr+dr*wi)
	movupd	%xmm4, (%rax,%rbx)	# y[p+half] = t
	add	%rdi, %rax		# next block
	dec	%rdx
	jnz	.Lbloop
	add	$16, %r14		# j++
	add	%r11, %rsi		# tw += step
	dec	%rcx
	jnz	.Ljloop
	shr	$1, %r8			# size /= 2
	shl	$1, %r10		# step *= 2
	jmp	.Lstage
.Lstages_done:

	# -------- in-place bit-reversal swap of y --------
	xor	%rcx, %rcx		# i = 0
	xor	%r9, %r9		# j = rev(i) = 0
.Lbr:
	cmp	%r9, %rcx		# i ? j
	jae	.Lbr_noswap		# swap only when i < j
	mov	%rcx, %rax
	shl	$4, %rax
	add	%r15, %rax		# &y[i]
	mov	%r9, %rdx
	shl	$4, %rdx
	add	%r15, %rdx		# &y[j]
	movupd	(%rax), %xmm0
	movupd	(%rdx), %xmm1
	movupd	%xmm1, (%rax)
	movupd	%xmm0, (%rdx)
.Lbr_noswap:
	mov	%r12, %r10
	shr	$1, %r10		# m = n/2
.Lbr_upd:
	test	%r10, %r10
	jz	.Lbr_done
	cmp	%r10, %r9		# j >= m ?
	jb	.Lbr_add
	sub	%r10, %r9		# j -= m
	shr	$1, %r10		# m >>= 1
	jmp	.Lbr_upd
.Lbr_add:
	add	%r10, %r9		# j += m
.Lbr_done:
	inc	%rcx
	cmp	%r12, %rcx
	jb	.Lbr

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	fft, .-fft

	.section	.rodata
	.p2align	4
.LCneglo:
	.quad	0x8000000000000000
	.quad	0x0000000000000000

	.section	.note.GNU-stack,"",@progbits
