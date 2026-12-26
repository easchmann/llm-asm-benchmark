# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Iterative radix-2 FFT: bit-reversal copy followed by butterfly stages.
# Uses scalar SSE2 double arithmetic. No calls. SysV AMD64 ABI.

	.text
	.p2align 4
	.globl	fft
	.type	fft, @function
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

	# ---- bits: smallest b with (1L << b) >= n ----
	xor	%ebx, %ebx		# bits = 0
	mov	$1, %rax
.Lbits_loop:
	cmp	%r12, %rax
	jge	.Lbits_done
	add	%rax, %rax
	inc	%rbx
	jmp	.Lbits_loop
.Lbits_done:

	# ---- bit-reversal copy: y[rev(i)] = x[i] ----
	xor	%r8d, %r8d		# i = 0
.Lcopy_loop:
	cmp	%r12, %r8
	jge	.Lcopy_done
	xor	%r9d, %r9d		# r = 0
	xor	%r10d, %r10d		# b = 0
.Lrev_loop:
	cmp	%rbx, %r10
	jge	.Lrev_done
	mov	%r8, %rax
	mov	%r10, %rcx
	shr	%cl, %rax		# i >> b
	and	$1, %rax		# bit b of i
	mov	%rbx, %rcx
	sub	%r10, %rcx
	dec	%rcx			# bits - 1 - b
	shl	%cl, %rax
	or	%rax, %r9		# r |= bit << (bits-1-b)
	inc	%r10
	jmp	.Lrev_loop
.Lrev_done:
	lea	(%r8,%r8), %rax		# 2*i
	movsd	(%r14,%rax,8), %xmm0	# x[2i]
	movsd	8(%r14,%rax,8), %xmm1	# x[2i+1]
	lea	(%r9,%r9), %rcx		# 2*r
	movsd	%xmm0, (%r15,%rcx,8)	# y[2r]
	movsd	%xmm1, 8(%r15,%rcx,8)	# y[2r+1]
	inc	%r8
	jmp	.Lcopy_loop
.Lcopy_done:

	# ---- butterfly stages ----
	mov	$2, %rbx		# len = 2
.Llen_loop:
	cmp	%r12, %rbx
	ja	.Lall_done		# unsigned: exits even if len overflows sign bit
	mov	%rbx, %r8
	shr	$1, %r8			# half = len/2
	mov	%r8, %r14
	shl	$4, %r14		# 16*half = byte offset from a to b
	mov	%r12, %rax
	xor	%edx, %edx
	div	%rbx			# rax = n / len
	mov	%rax, %r9		# step
	xor	%r10d, %r10d		# s = 0
.Ls_loop:
	cmp	%r12, %r10
	jae	.Ls_done
	mov	%r10, %rdx
	shl	$4, %rdx
	add	%r15, %rdx		# rdx = y + 16*s
	mov	%r13, %rdi		# rdi = &tw[0], advances by 16*step per j
	xor	%esi, %esi		# rsi = 16*j
	xor	%r11d, %r11d		# j = 0
.Lj_loop:
	cmp	%r8, %r11
	jae	.Lj_done
	lea	(%rdx,%rsi), %rcx	# rcx = a = y + 16*(s+j)
	movsd	(%rdi), %xmm4		# wr
	movsd	8(%rdi), %xmm5		# wi
	movsd	(%rcx,%r14), %xmm0	# b0
	movsd	8(%rcx,%r14), %xmm1	# b1
	movapd	%xmm4, %xmm2
	mulsd	%xmm0, %xmm2		# wr*b0
	movapd	%xmm5, %xmm3
	mulsd	%xmm1, %xmm3		# wi*b1
	subsd	%xmm3, %xmm2		# tr = wr*b0 - wi*b1
	mulsd	%xmm1, %xmm4		# wr*b1
	mulsd	%xmm0, %xmm5		# wi*b0
	addsd	%xmm5, %xmm4		# ti = wr*b1 + wi*b0
	movsd	(%rcx), %xmm0		# a0
	movsd	8(%rcx), %xmm1		# a1
	movapd	%xmm0, %xmm6
	subsd	%xmm2, %xmm6
	movsd	%xmm6, (%rcx,%r14)	# b0 = a0 - tr
	movapd	%xmm1, %xmm7
	subsd	%xmm4, %xmm7
	movsd	%xmm7, 8(%rcx,%r14)	# b1 = a1 - ti
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rcx)		# a0 = a0 + tr
	addsd	%xmm4, %xmm1
	movsd	%xmm1, 8(%rcx)		# a1 = a1 + ti
	mov	%r9, %rax
	shl	$4, %rax
	add	%rax, %rdi		# tw pointer += 16*step (next twiddle)
	add	$16, %rsi		# 16*j
	inc	%r11
	jmp	.Lj_loop
.Lj_done:
	add	%rbx, %r10		# s += len
	jmp	.Ls_loop
.Ls_done:
	add	%rbx, %rbx		# len *= 2
	jmp	.Llen_loop
.Lall_done:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
