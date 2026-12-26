	.text
	.globl	heat3d
	.type	heat3d, @function

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V arguments:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Register use after initialization:
 *   rbp = remaining time steps
 *   r8  = source array for the current half-step
 *   r9  = destination array for the current half-step
 *   r12 = n * 8                    (row stride, bytes)
 *   r13 = n * n * 8                (plane stride, bytes)
 *   r14 = n - 2                    (interior extent)
 *   r15 = (n - 2) / 4              (number of 4-wide vectors per row)
 *   rbx = (n - 2) % 4              (scalar tail length)
 *   r10 = -(n * 8)
 *   rcx = -(n * n * 8)
 *   ymm15/xmm15 = 0.125 in every lane
 */

	.macro HEAT3D_HALF_STEP
	/* Initialize row pointers to (i,j,k) = (1,1,1). */
	mov	%r14, %r11
	lea	8(%r8,%r13), %rdx
	add	%r12, %rdx
	lea	8(%r9,%r13), %rsi
	add	%r12, %rsi

0:					/* i loop */
	mov	%r14, %rdi

1:					/* j loop */
	mov	%r15, %rax
	test	%rax, %rax
	jz	3f

	.p2align 4
2:					/* four k values per iteration */
	/* i-direction contribution */
	vmovupd	(%rdx), %ymm0
	vmovupd	(%rdx,%r13,1), %ymm1
	vmovupd	(%rdx,%rcx,1), %ymm3
	vaddpd	%ymm0, %ymm0, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm4

	/* j-direction contribution */
	vmovupd	(%rdx,%r12,1), %ymm1
	vmovupd	(%rdx,%r10,1), %ymm3
	vaddpd	%ymm0, %ymm0, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4

	/* k-direction contribution */
	vmovupd	8(%rdx), %ymm1
	vmovupd	-8(%rdx), %ymm3
	vaddpd	%ymm0, %ymm0, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4

	vmovupd	%ymm4, (%rsi)

	add	$32, %rdx
	add	$32, %rsi
	dec	%rax
	jnz	2b

3:					/* scalar k tail */
	mov	%rbx, %rax
	test	%rax, %rax
	jz	5f

	.p2align 4
4:
	/* i-direction contribution */
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rdx,%r13,1), %xmm1
	vmovsd	(%rdx,%rcx,1), %xmm3
	vaddsd	%xmm0, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm4

	/* j-direction contribution */
	vmovsd	(%rdx,%r12,1), %xmm1
	vmovsd	(%rdx,%r10,1), %xmm3
	vaddsd	%xmm0, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4

	/* k-direction contribution */
	vmovsd	8(%rdx), %xmm1
	vmovsd	-8(%rdx), %xmm3
	vaddsd	%xmm0, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4

	vmovsd	%xmm4, (%rsi)

	add	$8, %rdx
	add	$8, %rsi
	dec	%rax
	jnz	4b

5:
	/*
	 * The row pointer is at k = n-1.  Moving forward two doubles
	 * reaches (i,j+1,k=1).
	 */
	add	$16, %rdx
	add	$16, %rsi
	dec	%rdi
	jnz	1b

	/*
	 * After the final j row the pointer is at (i,j=n-1,k=1).
	 * Moving forward two rows reaches (i+1,j=1,k=1).
	 */
	lea	(%rdx,%r12,2), %rdx
	lea	(%rsi,%r12,2), %rsi
	dec	%r11
	jnz	0b
	.endm

heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbp		/* remaining time steps */
	mov	%rdx, %r8		/* A */
	mov	%rcx, %r9		/* B */

	mov	%rsi, %r12
	shl	$3, %r12		/* row stride in bytes */

	mov	%rsi, %rax
	imul	%rsi, %rax
	shl	$3, %rax
	mov	%rax, %r13		/* plane stride in bytes */

	lea	-2(%rsi), %r14		/* interior extent */
	mov	%r14, %r15
	shr	$2, %r15		/* full YMM vectors per row */
	mov	%r14, %rbx
	and	$3, %rbx		/* scalar tail */

	mov	%r12, %r10
	neg	%r10
	mov	%r13, %rcx
	neg	%rcx

	vmovapd	.LC_one_eighth(%rip), %ymm15

	.p2align 4
	/* Each iteration performs A->B followed by B->A. */
.Ltime_step_loop:
	HEAT3D_HALF_STEP
	xchg	%r8, %r9
	HEAT3D_HALF_STEP
	xchg	%r8, %r9

	dec	%rbp
	jnz	.Ltime_step_loop

	vzeroupper

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align 5
.LC_one_eighth:
	.double	0.125, 0.125, 0.125, 0.125

	.section	.note.GNU-stack,"",@progbits
