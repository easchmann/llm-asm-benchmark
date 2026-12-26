	.text
	.globl	trmm
	.type	trmm, @function
	.p2align	4
trmm:
	# Save the callee-saved registers used below.
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	movq	%rdi, %r10
	salq	$3, %r10		# r10 = 8*m, A row stride
	movq	%rsi, %r11
	salq	$3, %r11		# r11 = 8*n, B row stride

	# All four lanes of ymm15 contain alpha.
	vbroadcastsd	%xmm0, %ymm15

	xorl	%ebx, %ebx		# i = 0
	movq	%r15, %rbp		# rbp = &B[0][0]
	movq	%r12, %r8
	decq	%r8			# t = m-i-1
	leaq	(%r14,%r10), %r9	# A[1][0] scan start for row 0

.Lrow_loop:
	xorl	%ecx, %ecx		# j = 0

	# Process complete groups of 16 columns.
.Lcolumns16_test:
	movq	%r13, %rdi
	subq	%rcx, %rdi		# n-j
	cmpq	$16, %rdi
	jb	.Lcolumns4_test

	vmovupd	 0(%rbp,%rcx,8), %ymm0
	vmovupd	32(%rbp,%rcx,8), %ymm1
	vmovupd	64(%rbp,%rcx,8), %ymm2
	vmovupd	96(%rbp,%rcx,8), %ymm3

	testq	%r8, %r8
	jz	.Lcolumns16_scale

	movq	%r8, %rax		# k-loop countdown
	movq	%r9, %rsi		# &A[i+1][i]
	leaq	(%rbp,%r11), %rdx
	leaq	(%rdx,%rcx,8), %rdx	# &B[i+1][j]

.Lcolumns16_k:
	vbroadcastsd	(%rsi), %ymm4	# A[k][i]

	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rdx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%rdx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	%r10, %rsi		# next A row, same column i
	addq	%r11, %rdx		# next B row, same columns
	decq	%rax
	jnz	.Lcolumns16_k

.Lcolumns16_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3

	vmovupd	%ymm0,  0(%rbp,%rcx,8)
	vmovupd	%ymm1, 32(%rbp,%rcx,8)
	vmovupd	%ymm2, 64(%rbp,%rcx,8)
	vmovupd	%ymm3, 96(%rbp,%rcx,8)

	addq	$16, %rcx
	jmp	.Lcolumns16_test

	# Process remaining complete groups of four columns.
.Lcolumns4_test:
	movq	%r13, %rdi
	subq	%rcx, %rdi
	cmpq	$4, %rdi
	jb	.Lscalar_test

	vmovupd	(%rbp,%rcx,8), %ymm0

	testq	%r8, %r8
	jz	.Lcolumns4_scale

	movq	%r8, %rax
	movq	%r9, %rsi
	leaq	(%rbp,%r11), %rdx
	leaq	(%rdx,%rcx,8), %rdx

.Lcolumns4_k:
	vbroadcastsd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	%r10, %rsi
	addq	%r11, %rdx
	decq	%rax
	jnz	.Lcolumns4_k

.Lcolumns4_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp,%rcx,8)
	addq	$4, %rcx
	jmp	.Lcolumns4_test

	# Handle the final zero through three columns scalarly.
.Lscalar_test:
	cmpq	%r13, %rcx
	jae	.Lrow_done

	vmovsd	(%rbp,%rcx,8), %xmm0

	testq	%r8, %r8
	jz	.Lscalar_scale

	movq	%r8, %rax
	movq	%r9, %rsi
	leaq	(%rbp,%r11), %rdx
	leaq	(%rdx,%rcx,8), %rdx

.Lscalar_k:
	vmovsd	(%rdx), %xmm5
	vmulsd	(%rsi), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	addq	%r10, %rsi
	addq	%r11, %rdx
	decq	%rax
	jnz	.Lscalar_k

.Lscalar_scale:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbp,%rcx,8)
	incq	%rcx
	jmp	.Lscalar_test

.Lrow_done:
	addq	%r11, %rbp		# &B[i+1][0]

	# A[i+1][i] -> A[i+2][i+1]: advance by 8*(m+1).
	leaq	8(%r9,%r10), %r9

	decq	%r8			# one fewer term in the next row
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
