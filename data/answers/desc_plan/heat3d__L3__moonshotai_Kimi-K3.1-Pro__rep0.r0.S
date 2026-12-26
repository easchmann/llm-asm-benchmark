	.section .rodata
	.p2align 3
.LC_two:
	.double	2.0
.LC_eighth:
	.double	0.125

	.text
	.p2align 4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Broadcast the constants used by both vector and scalar paths. */
	vbroadcastsd	.LC_two(%rip), %ymm14
	vbroadcastsd	.LC_eighth(%rip), %ymm15

	movq	%rdi, %r13		/* remaining time steps */
	movq	%rdx, %rbx		/* current source, initially A */
	movq	%rcx, %rbp		/* current destination, initially B */

	movq	%rsi, %r14
	salq	$3, %r14		/* R = 8*n */
	movq	%rsi, %r15
	imulq	%r14, %r15		/* P = 8*n*n */

	leaq	-1(%rsi), %rdi		/* U = n-1 */

	/* V = 1 + 4*floor((n-2)/4). */
	leaq	-2(%rsi), %rsi
	andq	$-4, %rsi
	incq	%rsi

.Ltime_loop:
	movl	$2, %r12d		/* two passes per time step */

.Lpass_loop:
	movl	$1, %r8d		/* i = 1 */

.Li_loop:
	/* Form the source and destination bases for row (i,1,0). */
	movq	%r8, %rdx
	imulq	%r15, %rdx		/* i*P */
	leaq	(%rbx,%rdx), %r11
	addq	%r14, %r11		/* source + i*P + R */
	leaq	(%rbp,%rdx), %rax
	addq	%r14, %rax		/* destination + i*P + R */

	movl	$1, %r9d		/* j = 1 */

.Lrow_loop:
	movl	$1, %r10d		/* k = 1 */
	leaq	8(%r11), %rcx		/* source centre pointer */

.Lvector_test:
	cmpq	%rsi, %r10
	jge	.Lscalar_test

	/* ymm0 = c, ymm1 = 2*c. */
	vmovupd	(%rcx), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm1

	/* di = (A(i-1,j,k) - 2*c) + A(i+1,j,k). */
	movq	%rcx, %rdx
	subq	%r15, %rdx
	vmovupd	(%rdx), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	leaq	(%rcx,%r15), %rdx
	vmovupd	(%rdx), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* Add dj = (A(i,j-1,k) - 2*c) + A(i,j+1,k). */
	movq	%rcx, %rdx
	subq	%r14, %rdx
	vmovupd	(%rdx), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	leaq	(%rcx,%r14), %rdx
	vmovupd	(%rdx), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* Add dk = (A(i,j,k-1) - 2*c) + A(i,j,k+1). */
	vmovupd	-8(%rcx), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	8(%rcx), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* Store c + 0.125*(di + dj + dk). */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0
	leaq	(%rax,%r10,8), %rdx
	vmovupd	%ymm0, (%rdx)

	addq	$4, %r10
	addq	$32, %rcx
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rdi, %r10
	jge	.Lrow_done

	/* Scalar tail, using the same operation order as the vector path. */
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm1

	movq	%rcx, %rdx
	subq	%r15, %rdx
	vmovsd	(%rdx), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	leaq	(%rcx,%r15), %rdx
	vmovsd	(%rdx), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	movq	%rcx, %rdx
	subq	%r14, %rdx
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	leaq	(%rcx,%r14), %rdx
	vmovsd	(%rdx), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmovsd	-8(%rcx), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	8(%rcx), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm0
	leaq	(%rax,%r10,8), %rdx
	vmovsd	%xmm0, (%rdx)

	incq	%r10
	addq	$8, %rcx
	jmp	.Lscalar_test

.Lrow_done:
	addq	%r14, %r11
	addq	%r14, %rax
	incq	%r9
	cmpq	%rdi, %r9
	jl	.Lrow_loop

	incq	%r8
	cmpq	%rdi, %r8
	jl	.Li_loop

	/* Alternate A->B and B->A. */
	xchgq	%rbx, %rbp
	decl	%r12d
	jne	.Lpass_loop

	decq	%r13
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
