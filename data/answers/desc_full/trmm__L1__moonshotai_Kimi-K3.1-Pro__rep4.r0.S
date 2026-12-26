	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Arguments: rdi = m, rsi = n, xmm0 = alpha,
	#            rdx = A, rcx = B.
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbp		# rbp = pointer to B[i][0]

	movq	%r13, %r10
	shlq	$3, %r10		# r10 = B row stride in bytes
	movq	%r12, %r11
	shlq	$3, %r11		# r11 = A row stride in bytes

	movq	%r13, %rdi
	andq	$-4, %rdi		# rdi = n rounded down to a multiple of 4

	vbroadcastsd	%xmm0, %ymm7	# ymm7 = alpha in all four lanes
	xorl	%ebx, %ebx		# rbx = i = 0

.Lrow_loop:
	# Number of contributing rows: m - i - 1.
	movq	%r12, %rax
	subq	%rbx, %rax
	decq	%rax
	jz	.Lscale_row

	# r8 initially points to B[i+1][0].
	leaq	(%rbp,%r10), %r8

	# r9 initially points to A[i+1][i].
	leaq	1(%rbx), %rcx
	imulq	%r12, %rcx
	addq	%rbx, %rcx
	leaq	(%r14,%rcx,8), %r9

.Lk_loop:
	vbroadcastsd	(%r9), %ymm1	# A[k][i]
	xorl	%esi, %esi		# j = 0

.Lupdate_vector:
	cmpq	%rdi, %rsi
	jae	.Lupdate_scalar

	vmovupd	(%rbp,%rsi,8), %ymm2
	vmovupd	(%r8,%rsi,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbp,%rsi,8)

	addq	$4, %rsi
	jmp	.Lupdate_vector

.Lupdate_scalar:
	cmpq	%r13, %rsi
	jae	.Lupdate_done

	vmovsd	(%r8,%rsi,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rbp,%rsi,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp,%rsi,8)

	incq	%rsi
	jmp	.Lupdate_scalar

.Lupdate_done:
	addq	%r11, %r9		# Next A[k][i]
	addq	%r10, %r8		# Next B[k][0]
	decq	%rax
	jnz	.Lk_loop

.Lscale_row:
	xorl	%esi, %esi		# j = 0

.Lscale_vector:
	cmpq	%rdi, %rsi
	jae	.Lscale_scalar

	vmovupd	(%rbp,%rsi,8), %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbp,%rsi,8)

	addq	$4, %rsi
	jmp	.Lscale_vector

.Lscale_scalar:
	cmpq	%r13, %rsi
	jae	.Lrow_done

	vmovsd	(%rbp,%rsi,8), %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp,%rsi,8)

	incq	%rsi
	jmp	.Lscale_scalar

.Lrow_done:
	incq	%rbx
	addq	%r10, %rbp
	cmpq	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
