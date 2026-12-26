	.section	.rodata
	.p2align	3
.LC_three:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# ymm15/xmm15 contain 3.0 in every required lane.
	vbroadcastsd	.LC_three(%rip), %ymm15

	# There are n-2 interior elements.  r10 is the first index after
	# the four-element vector portion, and r11 is the scalar end index.
	leaq	-2(%rsi), %r8
	movq	%r8, %r9
	andq	$-4, %r9
	leaq	1(%r9), %r10		# 1 + ((n-2) & ~3)
	leaq	-1(%rsi), %r11		# n-1

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	movl	$1, %eax
	cmpq	%r10, %rax
	jae	.Lb_scalar_entry

	.p2align	4
.Lb_vector_loop:
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lb_vector_loop

.Lb_scalar_entry:
	cmpq	%r11, %rax
	jae	.La_setup

	.p2align	4
.Lb_scalar_loop:
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	cmpq	%r11, %rax
	jb	.Lb_scalar_loop

.La_setup:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	movl	$1, %eax
	cmpq	%r10, %rax
	jae	.La_scalar_entry

	.p2align	4
.La_vector_loop:
	vmovupd	-8(%rcx,%rax,8), %ymm0
	vmovupd	(%rcx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	8(%rcx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)

	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.La_vector_loop

.La_scalar_entry:
	cmpq	%r11, %rax
	jae	.Ltime_next

	.p2align	4
.La_scalar_loop:
	vmovsd	-8(%rcx,%rax,8), %xmm0
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rcx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	cmpq	%r11, %rax
	jb	.La_scalar_loop

.Ltime_next:
	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
