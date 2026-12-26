	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments and derived loop bounds. */
	movq	%rdi, %r15		/* timesteps remaining */
	movq	%rdx, %r12		/* original A */
	movq	%rcx, %r13		/* original B */

	movq	%rsi, %rbx
	shlq	$3, %rbx		/* row stride = n * 8 */

	movq	%rsi, %rbp
	subq	$2, %rbp		/* last interior index = n - 2 */

	movq	%rbp, %r14
	shrq	$2, %r14
	shlq	$2, %r14
	incq	%r14			/* V = 1 + 4*floor((n-2)/4) */

	vbroadcastsd	.LC0(%rip), %ymm15

.Ltimestep:
	/* First sweep: B interior = 0.2 * five-point sum from A. */
	movq	%r12, %r8		/* source = A */
	movq	%r13, %r9		/* destination = B */

	movq	$1, %rdi		/* i = 1 */
	movq	%rbx, %r11		/* offset of row 1, column 0 */

.Lb_row:
	movq	$1, %rsi		/* j = 1 */
	leaq	8(%r11), %rdx		/* byte offset of (i, 1) */

.Lb_vector_test:
	cmpq	%r14, %rsi
	je	.Lb_scalar_test

	vmovupd	(%r8,%rdx), %ymm0	/* center */
	vmovupd	-8(%r8,%rdx), %ymm1	/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r8,%rdx), %ymm2	/* right */
	vaddpd	%ymm2, %ymm0, %ymm0

	leaq	(%r8,%rdx), %rax
	vmovupd	(%rax,%rbx), %ymm3	/* down */
	vaddpd	%ymm3, %ymm0, %ymm0
	subq	%rbx, %rax
	vmovupd	(%rax), %ymm4		/* up */
	vaddpd	%ymm4, %ymm0, %ymm0

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rdx)

	addq	$4, %rsi
	addq	$32, %rdx
	jmp	.Lb_vector_test

.Lb_scalar_test:
	cmpq	%rbp, %rsi
	jg	.Lb_row_done

	vmovsd	(%r8,%rdx), %xmm0	/* center */
	vmovsd	-8(%r8,%rdx), %xmm1	/* left */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r8,%rdx), %xmm2	/* right */
	vaddsd	%xmm2, %xmm0, %xmm0

	leaq	(%r8,%rdx), %rax
	vmovsd	(%rax,%rbx), %xmm3	/* down */
	vaddsd	%xmm3, %xmm0, %xmm0
	subq	%rbx, %rax
	vmovsd	(%rax), %xmm4		/* up */
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rdx)

	incq	%rsi
	addq	$8, %rdx
	jmp	.Lb_scalar_test

.Lb_row_done:
	incq	%rdi
	addq	%rbx, %r11
	cmpq	%rbp, %rdi
	jle	.Lb_row

	/* Second sweep: A interior = 0.2 * five-point sum from B. */
	movq	%r13, %r8		/* source = B */
	movq	%r12, %r9		/* destination = A */

	movq	$1, %rdi
	movq	%rbx, %r11

.La_row:
	movq	$1, %rsi
	leaq	8(%r11), %rdx

.La_vector_test:
	cmpq	%r14, %rsi
	je	.La_scalar_test

	vmovupd	(%r8,%rdx), %ymm0
	vmovupd	-8(%r8,%rdx), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r8,%rdx), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	leaq	(%r8,%rdx), %rax
	vmovupd	(%rax,%rbx), %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	subq	%rbx, %rax
	vmovupd	(%rax), %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rdx)

	addq	$4, %rsi
	addq	$32, %rdx
	jmp	.La_vector_test

.La_scalar_test:
	cmpq	%rbp, %rsi
	jg	.La_row_done

	vmovsd	(%r8,%rdx), %xmm0
	vmovsd	-8(%r8,%rdx), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r8,%rdx), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	leaq	(%r8,%rdx), %rax
	vmovsd	(%rax,%rbx), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	subq	%rbx, %rax
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rdx)

	incq	%rsi
	addq	$8, %rdx
	jmp	.La_scalar_test

.La_row_done:
	incq	%rdi
	addq	%rbx, %r11
	cmpq	%rbp, %rdi
	jle	.La_row

	decq	%r15
	jnz	.Ltimestep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
