	.text
	.globl	cholesky
	.type	cholesky, @function

cholesky:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r14
	pushq	%r15

	# r12 = n, rbx = row stride in bytes
	# rbp = address of row k, r14 = k, r15 = i
	movq	%rdi, %r12
	movq	%rsi, %rbp
	movq	%rdi, %rbx
	shlq	$3, %rbx
	xorl	%r14d, %r14d

.Louter:
	cmpq	%r12, %r14
	jae	.Lsuccess

	# Compute the next diagonal pivot:
	# xmm0 = A[k,k] - sum_{m=0}^{k-1} L[k,m]^2.
	movsd	(%rbp,%r14,8), %xmm0
	xorl	%ecx, %ecx

.Lpivot_sum:
	cmpq	%r14, %rcx
	jae	.Lpivot_ready
	movsd	(%rbp,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm2
	subsd	%xmm2, %xmm0
	incq	%rcx
	jmp	.Lpivot_sum

.Lpivot_ready:
	# Reject nonpositive pivots.  The unordered case is rejected as well.
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lfailure

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%rbp,%r14,8)

	# Compute column k below the diagonal.  Keep L[k,k] in xmm0.
	leaq	1(%r14), %r15
	movq	%rbp, %rdx
	addq	%rbx, %rdx		# rdx = address of row i

.Lrow_loop:
	cmpq	%r12, %r15
	jae	.Lcolumn_done

	# xmm1 = A[i,k] - sum_{m=0}^{k-1} L[i,m] * L[k,m].
	movsd	(%rdx,%r14,8), %xmm1
	xorl	%ecx, %ecx

.Ldot_loop:
	cmpq	%r14, %rcx
	jae	.Ldot_done
	movsd	(%rdx,%rcx,8), %xmm2
	mulsd	(%rbp,%rcx,8), %xmm2
	subsd	%xmm2, %xmm1
	incq	%rcx
	jmp	.Ldot_loop

.Ldot_done:
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx,%r14,8)

	incq	%r15
	addq	%rbx, %rdx
	jmp	.Lrow_loop

.Lcolumn_done:
	incq	%r14
	addq	%rbx, %rbp
	jmp	.Louter

.Lfailure:
	leaq	1(%r14), %rax
	jmp	.Lrestore

.Lsuccess:
	xorl	%eax, %eax

.Lrestore:
	popq	%r15
	popq	%r14
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
