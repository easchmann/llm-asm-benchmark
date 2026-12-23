	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the arguments and precompute row information. */
	movq	%rdi, %r12              /* r12 = n */
	leaq	0(,%rdi,8), %r13        /* r13 = row stride = 8*n */
	movq	%rdx, %r14              /* r14 = x2 base */
	movq	%rcx, %r15              /* r15 = y_1 base */
	movq	%rdi, %rdx
	andq	$-4, %rdx               /* rdx = n_vec = n & ~3 */

	/* rdi = rows remaining, rsi = &x1[i], r8 = &y_2[i],
	   r9 = current row of A. */
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0     /* Dot-product accumulator. */
	vbroadcastsd (%r8), %ymm3       /* Broadcast y_2[i]. */
	xorl	%ecx, %ecx              /* j = 0 */

.Lvector_test:
	cmpq	%rdx, %rcx
	jge	.Lreduce

	vmovupd	(%r9,%rcx,8), %ymm1     /* A[i,j..j+3] */
	vmovupd	(%r15,%rcx,8), %ymm2    /* y_1[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm1, %ymm1     /* A row elements * y_2[i] */
	vmovupd	(%r14,%rcx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rcx,8)

	addq	$4, %rcx
	jmp	.Lvector_test

.Lreduce:
	/* Reduce the four double-precision lanes of ymm0. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_test:
	cmpq	%r12, %rcx
	jge	.Lrow_finish

	vmovsd	(%r9,%rcx,8), %xmm1     /* A[i,j] */
	vmulsd	(%r15,%rcx,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1     /* A[i,j] * y_2[i] */
	vaddsd	(%r14,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rcx,8)

	incq	%rcx
	jmp	.Lscalar_test

.Lrow_finish:
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	addq	%r13, %r9               /* Next row of A. */
	addq	$8, %rsi                /* Next x1 element. */
	addq	$8, %r8                 /* Next y_2 element. */
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
