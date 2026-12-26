	.text
	.globl lu
	.type lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = ipiv
	xorq	%r15, %r15		# r15 = info
	movq	%r12, %rdi
	shlq	$3, %rdi		# rdi = row stride in bytes (n*8)
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm15		# xmm15 = sign-bit clear mask for fabs
	xorl	%ebx, %ebx		# rbx = k

kloop:
	cmpq	%r12, %rbx
	jge	done

	# r10 = &A[k][k]
	movq	%rbx, %rax
	imulq	%rdi, %rax
	addq	%r13, %rax
	leaq	(%rax,%rbx,8), %r10

	movq	%rbx, %rbp		# p = k
	movsd	(%r10), %xmm1
	andpd	%xmm15, %xmm1		# xmm1 = fabs(A[p][k])

	# pivot search
	leaq	1(%rbx), %r8		# i = k+1
	movq	%r10, %r9
piv:
	cmpq	%r12, %r8
	jge	pivdone
	addq	%rdi, %r9		# r9 = &A[i][k]
	movsd	(%r9), %xmm0
	andpd	%xmm15, %xmm0		# xmm0 = fabs(A[i][k])
	ucomisd	%xmm1, %xmm0
	jbe	pivskip			# if !(fabs(A[i][k]) > best), skip (NaN-safe)
	movapd	%xmm0, %xmm1
	movq	%r8, %rbp		# p = i
pivskip:
	incq	%r8
	jmp	piv
pivdone:
	movq	%rbp, (%r14,%rbx,8)	# ipiv[k] = p

	# xmm0 = A[p][k]
	movq	%rbp, %rax
	imulq	%rdi, %rax
	addq	%r13, %rax
	leaq	(%rax,%rbx,8), %rax
	movsd	(%rax), %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jp	nonzero			# unordered (NaN) != 0
	je	zeropiv			# equal to 0
nonzero:
	cmpq	%rbx, %rbp
	je	noswap
	# swap rows k and p
	movq	%rbx, %rcx
	imulq	%rdi, %rcx
	addq	%r13, %rcx		# rcx = row k base
	movq	%rbp, %rdx
	imulq	%rdi, %rdx
	addq	%r13, %rdx		# rdx = row p base
	xorl	%r8d, %r8d
swap:
	cmpq	%r12, %r8
	jge	noswap
	movsd	(%rcx,%r8,8), %xmm0
	movsd	(%rdx,%r8,8), %xmm1
	movsd	%xmm1, (%rcx,%r8,8)
	movsd	%xmm0, (%rdx,%r8,8)
	incq	%r8
	jmp	swap
noswap:
	# scale column k below the diagonal
	movsd	(%r10), %xmm3		# pivot A[k][k]
	leaq	1(%rbx), %r8
	movq	%r10, %r9
scl:
	cmpq	%r12, %r8
	jge	update
	addq	%rdi, %r9
	movsd	(%r9), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%r9)
	incq	%r8
	jmp	scl

zeropiv:
	testq	%r15, %r15
	jnz	update
	leaq	1(%rbx), %r15		# info = k+1
	
update:
	# rank-1 update of trailing submatrix
	movq	%rbx, %rcx
	imulq	%rdi, %rcx
	addq	%r13, %rcx		# rcx = row k base
	leaq	1(%rbx), %r8		# i = k+1
ui:
	cmpq	%r12, %r8
	jge	udone
	movq	%r8, %rax
	imulq	%rdi, %rax
	addq	%r13, %rax		# rax = row i base
	movsd	(%rax,%rbx,8), %xmm0	# A[i][k]
	leaq	1(%rbx), %r9		# j = k+1
uj:
	cmpq	%r12, %r9
	jge	ujdone
	movsd	(%rcx,%r9,8), %xmm1	# A[k][j]
	mulsd	%xmm0, %xmm1
	movsd	(%rax,%r9,8), %xmm2	# A[i][j]
	subsd	%xmm1, %xmm2
	movsd	%xmm2, (%rax,%r9,8)
	incq	%r9
	jmp	uj
ujdone:
	incq	%r8
	jmp	ui
udone:
	incq	%rbx
	jmp	kloop

done:
	movq	%r15, %rax

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
