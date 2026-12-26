	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A (row-major, in place)
# Returns 0 on success, or j+1 if the pivot at column j is not positive.
#
# Register use:
#   r12 = n            r13 = A base
#   r8  = n*8 (row stride in bytes)
#   r14 = j            r15 = j*n
#   rbx = &A[j*n]      r11 = &A[i*n] (current row i)
#   rdx = i            rcx = k
#   xmm0 = d           xmm1 = s           xmm2 = temp

cholesky:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12
	mov	%rsi, %r13
	mov	%r12, %r8
	shl	$3, %r8
	xor	%r14, %r14

outer:
	cmp	%r12, %r14
	jge	success

	mov	%r14, %r15
	imul	%r12, %r15
	lea	(%r13,%r15,8), %rbx		# rbx = &A[j*n]
	lea	(%r15,%r14,1), %rax		# rax = j*n + j
	movsd	(%r13,%rax,8), %xmm0		# d = A[j*n+j]

	xor	%ecx, %ecx
dloop:
	cmp	%r14, %rcx
	jge	ddone
	movsd	(%rbx,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	inc	%rcx
	jmp	dloop

ddone:
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0			# flags from d vs 0
	jbe	fail				# taken if !(d > 0), including NaN
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r13,%rax,8)		# A[j*n+j] = d

	lea	(%rbx,%r8,1), %r11		# &A[(j+1)*n]
	lea	1(%r14), %rdx			# i = j+1

iloop:
	cmp	%r12, %rdx
	jge	idone

	movsd	(%r11,%r14,8), %xmm1		# s = A[i*n+j]
	xor	%ecx, %ecx
kloop:
	cmp	%r14, %rcx
	jge	kdone
	movsd	(%r11,%rcx,8), %xmm2
	mulsd	(%rbx,%rcx,8), %xmm2
	subsd	%xmm2, %xmm1
	inc	%rcx
	jmp	kloop

kdone:
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%r11,%r14,8)		# A[i*n+j] = s / d
	add	%r8, %r11
	inc	%rdx
	jmp	iloop

idone:
	inc	%r14
	jmp	outer

success:
	xor	%eax, %eax
	jmp	epilogue

fail:
	lea	1(%r14), %rax

epilogue:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
