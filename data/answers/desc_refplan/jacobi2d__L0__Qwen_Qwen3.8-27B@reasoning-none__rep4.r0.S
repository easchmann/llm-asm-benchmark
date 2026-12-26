	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	.section	.rodata
LCST_0_2:
	.dq	0x3FC999999999999A
	.size	LCST_0_2, 8

	.text
jacobi2d:
	pushq	%rbx
	pushq	%r12
	vmovsd	LCST_0_2(%rip), %xmm15

	# rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq	%rsi, %r12
	leaq	(%rdi,%rdi), %r14
	movq	%rdx, %rbx
	movq	%rcx, %r11

.Louter:
	testq	%r14, %r14
	jle	.Ldone

	movq	%r12, %r15
	shlq	$3, %r15		# r15 = 8*n

	movq	$1, %r13		# r13 = i = 1

.Lrow:
	leaq	-1(%r12), %r8	# r8 = n-1
	cmpq	%r8, %r13
	jae	.Lrow_done

	movq	%r13, %rax
	imulq	%r12, %rax		# rax = n*i
	shlq	$3, %rax		# rax = 8*n*i
	leaq	(%rbx,%rax), %r9	# r9 = src[i]
	leaq	(%r11,%rax), %r10	# r10 = dst[i]
	leaq	(%r9,%r15), %r11	# r11 = src[i+1]
	leaq	-(%r15)(%r9), %r8	# r8 = src[i-1]

	movq	$1, %rax		# rax = j
.Lsc:
	leaq	-2(%r12), %r15	# r15 = n-2
	cmpq	%r15, %rax
	jae	.Lrow_next

	leaq	(%r9,%rax,8), %r15	# &src[i][j]
	movsd	(%r15), %xmm0
	movsd	-8(%r15), %xmm1
	addsd	%xmm1, %xmm0
	movsd	8(%r15), %xmm1
	addsd	%xmm1, %xmm0
	leaq	(%r8,%rax,8), %r15	# &src[i-1][j]
	movsd	(%r15), %xmm1
	addsd	%xmm1, %xmm0
	leaq	(%r11,%rax,8), %r15	# &src[i+1][j]
	movsd	(%r15), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	LCST_0_2(%rip), %xmm0
	leaq	(%r10,%rax,8), %r15	# &dst[i][j]
	movsd	%xmm0, (%r15)

	addq	$1, %rax
	jmp	.Lsc

.Lrow_next:
	addq	$1, %r13
	jmp	.Lrow

.Lrow_done:
	xchgq	%rbx, %r11
	decq	%r14
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
