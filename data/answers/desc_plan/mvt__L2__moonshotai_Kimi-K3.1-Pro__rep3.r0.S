	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments in callee-saved registers. */
	movq	%rdi, %rbx		/* n */
	movq	%rsi, %r12		/* x1 */
	movq	%rdx, %r13		/* x2 */
	movq	%rcx, %r14		/* y_1 */
	movq	%r8,  %r15		/* y_2 */
	movq	%r9,  %rdi		/* current A row */

	movq	%rbx, %r10
	andq	$-4, %r10		/* n rounded down to a multiple of 4 */
	leaq	0(,%rbx,8), %r11	/* row stride: 8*n bytes */

	xorl	%esi, %esi		/* i = 0 */

.Louter_loop:
	cmpq	%rbx, %rsi
	jae	.Ldone

	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane dot-product sum */
	vbroadcastsd (%r15,%rsi,8), %ymm3	/* y_2[i] */
	xorl	%edx, %edx		/* j = 0 */

.Lvector_loop:
	cmpq	%r10, %rdx
	jae	.Lreduce_sum

	vmovupd	(%rdi,%rdx,8), %ymm1	/* A[i,j..j+3] */
	vmovupd	(%r14,%rdx,8), %ymm2	/* y_1[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm1, %ymm1	/* A elements * y_2[i] */
	vmovupd	(%r13,%rdx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rdx,8)

	addq	$4, %rdx
	jmp	.Lvector_loop

.Lreduce_sum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_tail:
	cmpq	%rbx, %rdx
	jae	.Lrow_done

	vmovsd	(%rdi,%rdx,8), %xmm1	/* A[i,j] */
	vmulsd	(%r14,%rdx,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r13,%rdx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rdx,8)

	incq	%rdx
	jmp	.Lscalar_tail

.Lrow_done:
	vaddsd	(%r12,%rsi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rsi,8)

	addq	%r11, %rdi		/* next row of A */
	incq	%rsi
	jmp	.Louter_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
