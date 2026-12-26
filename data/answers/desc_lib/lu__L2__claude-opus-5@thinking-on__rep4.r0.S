/* call-id: 515001 */
/* long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv
 *
 * LU factorisation with partial pivoting (row-major, unblocked right-looking).
 */

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n        */
	movq	%rsi, %r13		/* A        */
	movq	%rdx, %r14		/* ipiv     */
	xorl	%r15d, %r15d		/* ret = 0  */

	testq	%r12, %r12
	jle	.Ldone

	movq	%r12, %rbp
	shlq	$3, %rbp		/* row stride in bytes = 8*n */
	xorl	%ebx, %ebx		/* k = 0 */
	vmovapd	.Labsmask(%rip), %xmm5

/* ------------------------------------------------------------------ */
.Lkloop:
	movq	%rbx, %rax
	imulq	%rbp, %rax
	addq	%r13, %rax
	movq	%rax, %r9		/* r9  = &A[k*n]    */
	leaq	(%rax,%rbx,8), %r10	/* r10 = &A[k*n+k]  */

	/* --- pivot search: p = argmax_{i>=k} |A[i*n+k]| (smallest index) --- */
	movq	%rbx, %r11		/* p = k */
	vmovsd	(%r10), %xmm0
	vandpd	%xmm5, %xmm0, %xmm0	/* maxv = |A[k][k]| */
	movq	%rbx, %rcx		/* i = k */
	movq	%r10, %rax		/* ptr = &A[i*n+k] */
.Lpiv:
	incq	%rcx
	cmpq	%r12, %rcx
	jge	.Lpivdone
	addq	%rbp, %rax
	vmovsd	(%rax), %xmm1
	vandpd	%xmm5, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1
	jbe	.Lpiv			/* also taken when unordered */
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %r11
	jmp	.Lpiv
.Lpivdone:
	movq	%r11, (%r14,%rbx,8)	/* ipiv[k] = p */

	/* --- zero pivot? --- */
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jp	.Lnonzero		/* NaN -> not a zero pivot */
	jne	.Lnonzero
	testq	%r15, %r15
	jnz	.Lnext
	leaq	1(%rbx), %r15		/* first singular step: ret = k+1 */
	jmp	.Lnext

/* ------------------------------------------------------------------ */
.Lnonzero:
	cmpq	%rbx, %r11
	je	.Lnoswap
	/* swap whole rows k and p */
	movq	%r11, %rax
	imulq	%rbp, %rax
	addq	%r13, %rax		/* &A[p*n] */
	xorl	%ecx, %ecx
.Lswap:
	vmovsd	(%r9,%rcx,8), %xmm0
	vmovsd	(%rax,%rcx,8), %xmm1
	vmovsd	%xmm1, (%r9,%rcx,8)
	vmovsd	%xmm0, (%rax,%rcx,8)
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lswap
.Lnoswap:

	vmovsd	(%r10), %xmm4		/* pivot value */
	movq	%r12, %rdi
	subq	%rbx, %rdi
	decq	%rdi			/* ncols = n - k - 1 */
	movq	%rbx, %rcx		/* i = k            */
	movq	%r10, %r8		/* &A[i*n+k]        */

.Lrow:
	incq	%rcx
	cmpq	%r12, %rcx
	jge	.Lnext
	addq	%rbp, %r8		/* &A[i*n+k] */
	vmovsd	(%r8), %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)		/* L factor */
	testq	%rdi, %rdi
	jle	.Lrow

	vbroadcastsd (%r8), %ymm3
	leaq	8(%r10), %rsi		/* &A[k*n+k+1] */
	leaq	8(%r8), %rdx		/* &A[i*n+k+1] */
	movq	%rdi, %rax
	cmpq	$4, %rax
	jl	.Ltail
.Lv4:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Lv4
.Ltail:
	testq	%rax, %rax
	jle	.Lrow
.Ltl:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	(%rdx), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jnz	.Ltl
	jmp	.Lrow

/* ------------------------------------------------------------------ */
.Lnext:
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Lkloop

.Ldone:
	movq	%r15, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section .rodata
	.align	16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
