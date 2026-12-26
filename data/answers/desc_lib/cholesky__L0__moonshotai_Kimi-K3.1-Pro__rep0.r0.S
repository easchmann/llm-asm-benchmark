	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	# rdi = n, rsi = A
	# r8  = j
	# r9  = row stride in bytes (n * 8)
	# r10 = address of row j
	# r11 = i
	# rcx = address of row i
	# rdx = k

	movq	%rdi, %r9
	shlq	$3, %r9
	movq	%rsi, %r10
	xorl	%r8d, %r8d

.Louter_loop:
	cmpq	%rdi, %r8
	jge	.Lsuccess

	# d = A[j*n + j]
	movsd	(%r10,%r8,8), %xmm0
	xorl	%edx, %edx

.Ldiagonal_sum:
	cmpq	%r8, %rdx
	jge	.Ldiagonal_sum_done
	movsd	(%r10,%rdx,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Ldiagonal_sum

.Ldiagonal_sum_done:
	# Return j + 1 unless d > 0.  UCOMISD also makes JBE
	# take the failure path when d is NaN.
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lfailure

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%r8,8)

	# i = j + 1, and row i initially follows row j.
	leaq	1(%r8), %r11
	leaq	(%r10,%r9), %rcx

.Lrow_loop:
	cmpq	%rdi, %r11
	jge	.Lnext_column

	# s = A[i*n + j]
	movsd	(%rcx,%r8,8), %xmm1
	xorl	%edx, %edx

.Lrow_sum:
	cmpq	%r8, %rdx
	jge	.Lrow_sum_done
	movsd	(%rcx,%rdx,8), %xmm2
	mulsd	(%r10,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
	incq	%rdx
	jmp	.Lrow_sum

.Lrow_sum_done:
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%rcx,%r8,8)
	incq	%r11
	addq	%r9, %rcx
	jmp	.Lrow_loop

.Lnext_column:
	incq	%r8
	addq	%r9, %r10
	jmp	.Louter_loop

.Lfailure:
	leaq	1(%r8), %rax
	ret

.Lsuccess:
	xorl	%eax, %eax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
