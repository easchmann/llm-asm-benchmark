	.section	.rodata
	.p2align	3
.LC_point_two:
	.double	0.2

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

	/* Save arguments and derive loop invariants. */
	movq	%rdi, %rbx		/* remaining time steps */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* B */

	movq	%rsi, %r14
	salq	$3, %r14		/* row stride s = 8*n */
	leaq	-2(%rsi), %r15		/* m = n-2 */

	movq	%r15, %rax
	shrq	$2, %rax		/* q = floor(m/4) */
	salq	$5, %rax
	movq	%rax, %rdx		/* V = 32*q */

	vbroadcastsd	.LC_point_two(%rip), %ymm15
	xorl	%ebp, %ebp		/* first pass: A -> B */

.Lpass_setup:
	testl	%ebp, %ebp
	jne	.Lsetup_b_to_a

	movq	%r12, %rdi		/* source = A */
	movq	%r13, %rcx		/* destination = B */
	jmp	.Lsetup_row_pointers

.Lsetup_b_to_a:
	movq	%r13, %rdi		/* source = B */
	movq	%r12, %rcx		/* destination = A */

.Lsetup_row_pointers:
	leaq	8(%rdi), %r8		/* source row i-1, column 1 */
	leaq	8(%rdi,%r14), %r9	/* source row i, column 1 */
	leaq	8(%rdi,%r14,2), %r10	/* source row i+1, column 1 */
	leaq	8(%rcx,%r14), %r11	/* destination row i, column 1 */
	movq	%r15, %rsi		/* m interior rows */

.Lrow_loop:
	xorl	%eax, %eax		/* k = 0 */
	cmpq	%rdx, %rax
	jae	.Lscalar_tail_setup

	.p2align	4
.Lvector_loop:
	vmovupd	(%r9,%rax), %ymm0	/* center */
	vmovupd	-8(%r9,%rax), %ymm1	/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r9,%rax), %ymm1	/* right */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r10,%rax), %ymm1	/* lower */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r8,%rax), %ymm1	/* upper */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)

	addq	$32, %rax
	cmpq	%rdx, %rax
	jb	.Lvector_loop

.Lscalar_tail_setup:
	/* tail = m - V/8, in the range 0 through 3 */
	movq	%r15, %rcx
	movq	%rax, %rdi
	shrq	$3, %rdi
	subq	%rdi, %rcx
	jz	.Lrow_advance

	.p2align	4
.Lscalar_loop:
	vmovsd	(%r9,%rax), %xmm0
	vaddsd	-8(%r9,%rax), %xmm0, %xmm0
	vaddsd	8(%r9,%rax), %xmm0, %xmm0
	vaddsd	(%r10,%rax), %xmm0, %xmm0
	vaddsd	(%r8,%rax), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$8, %rax
	decq	%rcx
	jnz	.Lscalar_loop

.Lrow_advance:
	addq	%r14, %r8
	addq	%r14, %r9
	addq	%r14, %r10
	addq	%r14, %r11
	decq	%rsi
	jnz	.Lrow_loop

	testl	%ebp, %ebp
	jne	.Ltime_step_done
	movl	$1, %ebp
	jmp	.Lpass_setup		/* perform B -> A sweep */

.Ltime_step_done:
	decq	%rbx
	jz	.Ldone
	xorl	%ebp, %ebp
	jmp	.Lpass_setup		/* next time step, A -> B first */

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
