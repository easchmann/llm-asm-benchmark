	.text
	.globl	lu
	.type	lu,@function
	.p2align	4

/*
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv   (System V AMD64)
 */
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n                    */
	movq	%rsi, %r13		/* r13 = A                    */
	movq	%rdx, %r14		/* r14 = ipiv                 */
	xorl	%r15d, %r15d		/* r15 = info = 0             */
	leaq	(,%rdi,8), %rbp		/* rbp = 8*n (row stride)     */

	pcmpeqd	%xmm15, %xmm15
	psrlq	$1, %xmm15		/* xmm15 = |.| mask           */

	xorl	%ebx, %ebx		/* rbx = k = 0                */

	.p2align	4
.Lk_loop:
	movq	%rbx, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %r11	/* r11 = &A[k][0]             */
	leaq	(%r11,%rbx,8), %r9	/* r9  = &A[k][k]             */

	/* ---- pivot search: p = argmax_{i>=k} |A[i][k]| ---- */
	movq	%rbx, %rdx		/* rdx = p = k                */
	movq	%r9, %r8		/* r8  = &A[p][k]             */
	movsd	(%r9), %xmm0
	andpd	%xmm15, %xmm0		/* xmm0 = |A[k][k]|           */
	leaq	1(%rbx), %rsi		/* rsi = i = k+1              */
	cmpq	%r12, %rsi
	jge	.Lsearch_done
	leaq	(%r9,%rbp), %r10	/* r10 = &A[i][k]             */
	.p2align	4
.Lsearch_loop:
	movsd	(%r10), %xmm1
	andpd	%xmm15, %xmm1
	ucomisd	%xmm0, %xmm1		/* |A[i][k]| ? |A[p][k]|      */
	jbe	.Lsearch_cont		/* not strictly greater       */
	movapd	%xmm1, %xmm0
	movq	%r10, %r8
	movq	%rsi, %rdx		/* p = i                      */
.Lsearch_cont:
	addq	%rbp, %r10
	incq	%rsi
	cmpq	%r12, %rsi
	jl	.Lsearch_loop
.Lsearch_done:
	movq	%rdx, (%r14,%rbx,8)	/* ipiv[k] = p                */

	/* ---- if (A[p][k] != 0.0) ... else if (!info) info = k+1 ---- */
	movsd	(%r8), %xmm2
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	jp	.Lnonzero		/* NaN counts as != 0.0       */
	jne	.Lnonzero
	testq	%r15, %r15
	jnz	.Lupdate
	leaq	1(%rbx), %r15		/* info = k+1                 */
	jmp	.Lupdate

	.p2align	4
.Lnonzero:
	/* ---- if (p != k) swap rows k and p ---- */
	cmpq	%rdx, %rbx
	je	.Lnoswap
	movq	%rdx, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %rax	/* rax = &A[p][0]             */
	xorl	%ecx, %ecx
	movq	%r12, %rdi
	shrq	$2, %rdi
	jz	.Lswap_tail
	.p2align	4
.Lswap_vec:
	vmovupd	(%r11,%rcx), %ymm0
	vmovupd	(%rax,%rcx), %ymm1
	vmovupd	%ymm1, (%r11,%rcx)
	vmovupd	%ymm0, (%rax,%rcx)
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lswap_vec
.Lswap_tail:
	movq	%r12, %rdi
	andq	$3, %rdi
	jz	.Lnoswap
	.p2align	4
.Lswap_loop:
	movsd	(%r11,%rcx), %xmm0
	movsd	(%rax,%rcx), %xmm1
	movsd	%xmm1, (%r11,%rcx)
	movsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	decq	%rdi
	jnz	.Lswap_loop

	.p2align	4
.Lnoswap:
	/* ---- A[i][k] /= A[k][k]  for i = k+1 .. n-1 ---- */
	movsd	(%r9), %xmm0		/* xmm0 = A[k][k] after swap  */
	movq	%r12, %rdi
	subq	%rbx, %rdi
	decq	%rdi			/* m = n-k-1                  */
	jle	.Lupdate
	leaq	(%r9,%rbp), %rcx	/* &A[k+1][k]                 */
	.p2align	4
.Lscale_loop:
	movsd	(%rcx), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%rcx)
	addq	%rbp, %rcx
	decq	%rdi
	jnz	.Lscale_loop

	.p2align	4
.Lupdate:
	/* ---- A[i][j] -= A[i][k] * A[k][j]  for i,j > k ---- */
	movq	%r12, %rdi
	subq	%rbx, %rdi
	decq	%rdi			/* rdi = n-k-1  (#columns)    */
	jle	.Lk_next
	movq	%rdi, %rsi		/* rsi = n-k-1  (#rows)       */
	leaq	(%r9,%rbp), %r8		/* r8  = &A[k+1][k]           */
	leaq	8(%r9), %r10		/* r10 = &A[k][k+1]           */
	.p2align	4
.Li_loop:
	vbroadcastsd	(%r8), %ymm4	/* ymm4 = A[i][k]             */
	leaq	8(%r8), %rax		/* rax = &A[i][k+1]           */
	xorl	%ecx, %ecx
	movq	%rdi, %r11
	shrq	$3, %r11		/* 8 doubles per iteration    */
	jz	.Lu_rem
	.p2align	4
.Lu_vec8:
	vmovupd	(%r10,%rcx), %ymm1
	vmovupd	32(%r10,%rcx), %ymm5
	vmovupd	(%rax,%rcx), %ymm3
	vmovupd	32(%rax,%rcx), %ymm6
	vmulpd	%ymm1, %ymm4, %ymm2
	vmulpd	%ymm5, %ymm4, %ymm7
	vsubpd	%ymm2, %ymm3, %ymm3
	vsubpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm3, (%rax,%rcx)
	vmovupd	%ymm6, 32(%rax,%rcx)
	addq	$64, %rcx
	decq	%r11
	jnz	.Lu_vec8
.Lu_rem:
	movq	%rdi, %r11
	andq	$7, %r11
	jz	.Li_next
	.p2align	4
.Lu_scal:
	movsd	(%r10,%rcx), %xmm1
	mulsd	(%r8), %xmm1		/* A[k][j] * A[i][k]          */
	movsd	(%rax,%rcx), %xmm3
	subsd	%xmm1, %xmm3
	movsd	%xmm3, (%rax,%rcx)
	addq	$8, %rcx
	decq	%r11
	jnz	.Lu_scal
.Li_next:
	addq	%rbp, %r8
	decq	%rsi
	jnz	.Li_loop

.Lk_next:
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Lk_loop

	movq	%r15, %rax		/* return info                */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
