/*  B := alpha * A^T * B
 *  A : m x m unit lower triangular (row-major, diagonal = 1, only A[k][i], k > i, used)
 *  B : m x n (row-major), overwritten in place
 *
 *  SysV: m=%rdi, n=%rsi, alpha=%xmm0, A=%rdx, B=%rcx
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vzeroupper

	leaq	0(,%rsi,8), %r13	/* r13 = 8*n : row stride of B */
	leaq	0(,%rdi,8), %r14	/* r14 = 8*m : step down a column of A */
	movq	%rsi, %r12
	andq	$-4, %r12		/* r12 = n & -4 : vector part length */

	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = alpha in every lane */

	xorq	%r9, %r9		/* i = 0 */
	movq	%rcx, %r8		/* r8  = &B[i][0] */
	movq	%rdx, %r15		/* r15 = &A[i][i] */

.Lrow:
	cmpq	%rdi, %r9		/* loop while i < m */
	jae	.Ldone

	/* --- k loop: B[i][:] += sum_{k>i} A[k][i] * B[k][:] --- */
	movq	%rdi, %r11
	subq	%r9, %r11
	decq	%r11			/* r11 = m - i - 1 : number of k iterations */
	jz	.Lscale			/* last row: nothing to add */

	leaq	(%r15,%r14), %rax	/* rax = &A[i+1][i] */
	leaq	(%r8,%r13), %r10	/* r10 = &B[i+1][0] */

.Lk:
	vbroadcastsd	(%rax), %ymm2
	xorq	%rbx, %rbx		/* j = 0 */
.Lkvec:
	cmpq	%r12, %rbx		/* vector part: j < n & -4 */
	jae	.Lksc
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lkvec

.Lksc:					/* scalar tail: j < n */
	cmpq	%rsi, %rbx
	jae	.Lknext
	vmovsd	(%r8,%rbx,8), %xmm3
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lksc

.Lknext:
	addq	%r14, %rax		/* next A row: A[k+1][i] */
	addq	%r13, %r10		/* next B row: B[k+1][:] */
	decq	%r11
	jnz	.Lk

	/* --- scale row i of B by alpha --- */
.Lscale:
	xorq	%rbx, %rbx
.Lsvec:
	cmpq	%r12, %rbx
	jae	.Lssc
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lsvec

.Lssc:
	cmpq	%rsi, %rbx
	jae	.Lnext
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lssc

	/* --- next row --- */
.Lnext:
	addq	%r13, %r8		/* &B[i+1][0] */
	leaq	8(%r15,%r14), %r15	/* &A[i+1][i+1] */
	incq	%r9
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
