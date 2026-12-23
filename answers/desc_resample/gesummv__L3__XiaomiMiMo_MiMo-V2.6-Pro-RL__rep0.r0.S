	/*	void gesummv(long n, double alpha, double beta,
			     const double *A, const double *B,
			     double *tmp, const double *x, double *y)

		System V x86-64:
		  n     : %rdi
		  alpha : %xmm0
		  beta  : %xmm1
		  A     : %rsi
		  B     : %rdx
		  tmp   : %rcx   (scratch, unused here)
		  x     : %r8
		  y     : %r9

		y[i] = alpha * (A[i,*] . x) + beta * (B[i,*] . x)
	*/

	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		/* rows remaining          */
	movq	%rdi, %r12
	shlq	$3, %r12		/* row stride (8*n bytes)  */
	movq	%rsi, %r13		/* A row pointer           */
	movq	%rdx, %r14		/* B row pointer           */
	movq	%r8,  %rbx		/* x base pointer          */
	movq	%r9,  %r15		/* y pointer               */

	/* broadcast alpha and beta */
	subq	$16, %rsp
	vmovsd	%xmm0, (%rsp)
	vmovsd	%xmm1, 8(%rsp)
	vbroadcastsd (%rsp),  %ymm12	/* [alpha, alpha, alpha, alpha] */
	vbroadcastsd 8(%rsp), %ymm13	/* [beta,  beta,  beta,  beta ] */
	addq	$16, %rsp

	testq	%rbp, %rbp
	jz	.Ldone

	.p2align 4
.Lrow:
	/* ymm6/ymm7 : A[i,*] . x   (4 lanes each)  */
	/* ymm8/ymm9 : B[i,*] . x   (4 lanes each)  */
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	/* scalar tails */
	vxorpd	%xmm10, %xmm10, %xmm10
	vxorpd	%xmm11, %xmm11, %xmm11

	movq	%r13, %rsi		/* A scan pointer          */
	movq	%r14, %rdx		/* B scan pointer          */
	movq	%rbx, %rcx		/* x scan pointer          */

	movq	%rdi, %rax
	shrq	$3, %rax		/* n / 8                   */
	je	.Ltail

	.p2align 4
.Lvec8:
	vmovupd	(%rsi), %ymm0		/* A[i][j+0..3]            */
	vmovupd	32(%rsi), %ymm1		/* A[i][j+4..7]            */
	vmovupd	(%rdx), %ymm2		/* B[i][j+0..3]            */
	vmovupd	32(%rdx), %ymm3		/* B[i][j+4..7]            */
	vmovupd	(%rcx), %ymm4		/* x[j+0..3]               */
	vmovupd	32(%rcx), %ymm5		/* x[j+4..7]               */
	vmulpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm0, %ymm6, %ymm6
	vaddpd	%ymm1, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm8, %ymm8
	vaddpd	%ymm3, %ymm9, %ymm9
	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %rcx
	decq	%rax
	jnz	.Lvec8

.Ltail:
	movq	%rdi, %rax
	andq	$7, %rax		/* n % 8                   */
	je	.Lcombine

.Ltail_loop:
	vmovsd	(%rsi), %xmm0
	vmulsd	(%rcx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm10
	vmovsd	(%rdx), %xmm2
	vmulsd	(%rcx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm11, %xmm11
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jnz	.Ltail_loop

.Lcombine:
	/* ymm6 = alpha*sumA + beta*sumB  (folded before the reduction) */
	vmulpd	%ymm12, %ymm6, %ymm6
	vmulpd	%ymm13, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vmulpd	%ymm12, %ymm7, %ymm7
	vmulpd	%ymm13, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6

	/* horizontal sum of ymm6                                   */
	vextractf128 $1, %ymm6, %xmm7
	vaddpd	%xmm7, %xmm6, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6	/* total in the low lane    */

	/* scalar tail contribution: alpha*t10 + beta*t11            */
	vmulsd	%xmm12, %xmm10, %xmm10
	vmulsd	%xmm13, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm6, %xmm6

	vmovsd	%xmm6, (%r15)

	addq	%r12, %r13		/* next row of A            */
	addq	%r12, %r14		/* next row of B            */
	addq	$8, %r15		/* next element of y        */
	decq	%rbp
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
