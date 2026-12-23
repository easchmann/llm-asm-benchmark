	.text
	.globl	lu
	.type	lu,@function
	.p2align	4
lu:
	/* long lu(long n, double *A, long *ipiv) */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n                */
	movq	%rsi, %r13		/* r13 = A                */
	movq	%rdx, %r14		/* r14 = ipiv             */
	xorl	%r15d, %r15d		/* r15 = info = 0         */
	leaq	(,%rdi,8), %rbp		/* rbp = 8*n (row stride) */
	xorl	%ebx, %ebx		/* rbx = k = 0            */

	pcmpeqd	%xmm7, %xmm7
	psrlq	$1, %xmm7		/* xmm7 = 0x7fff...ff     */

	.p2align	4
.Lk_loop:
	cmpq	%r12, %rbx
	jge	.Lreturn

	movq	%rbx, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %r11	/* r11 = &A[k][0]         */
	leaq	(%r11,%rbx,8), %r9	/* r9  = &A[k][k]         */

	/* ---- pivot search: p = argmax_{i>=k} |A[i][k]| ---- */
	movq	%rbx, %rdx		/* rdx = p  = k           */
	movq	%r9, %r8		/* r8  = &A[p][k]         */
	movsd	(%r9), %xmm0
	andpd	%xmm7, %xmm0		/* xmm0 = |A[p][k]|       */
	leaq	1(%rbx), %rsi		/* rsi = i = k+1          */
	cmpq	%r12, %rsi
	jge	.Lsearch_done
	leaq	(%r9,%rbp), %r10	/* r10 = &A[i][k]         */
.Lsearch_loop:
	movsd	(%r10), %xmm1
	andpd	%xmm7, %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lsearch_cont		/* not (|A[i][k]| > |A[p][k]|) */
	movapd	%xmm1, %xmm0
	movq	%r10, %r8
	movq	%rsi, %rdx		/* p = i                  */
.Lsearch_cont:
	addq	%rbp, %r10
	incq	%rsi
	cmpq	%r12, %rsi
	jl	.Lsearch_loop
.Lsearch_done:
	movq	%rdx, (%r14,%rbx,8)	/* ipiv[k] = p            */

	/* ---- if (A[p][k] != 0.0) ... ---- */
	xorpd	%xmm3, %xmm3
	movsd	(%r8), %xmm2
	ucomisd	%xmm3, %xmm2
	jp	.Lnonzero		/* NaN != 0.0  -> true    */
	jne	.Lnonzero
	testq	%r15, %r15		/* else if (!info)        */
	jnz	.Lupdate
	leaq	1(%rbx), %r15		/* info = k+1             */
	jmp	.Lupdate

	.p2align	4
.Lnonzero:
	/* ---- if (p != k) swap rows k and p ---- */
	cmpq	%rdx, %rbx
	je	.Lnoswap
	movq	%rdx, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %rax	/* rax = &A[p][0]         */
	xorl	%ecx, %ecx
	movq	%r12, %rdi
	shrq	$2, %rdi
	jz	.Lswap_tail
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
.Lswap_loop:
	movsd	(%r11,%rcx), %xmm0
	movsd	(%rax,%rcx), %xmm1
	movsd	%xmm1, (%r11,%rcx)
	movsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	decq	%rdi
	jnz	.Lswap_loop

.Lnoswap:
	/* ---- A[i][k] /= A[k][k]  (i = k+1 .. n-1) ---- */
	movsd	(%r9), %xmm0		/* xmm0 = pivot = A[k][k] */
	movq	%r12, %rdi
	subq	%rbx, %rdi
	decq	%rdi			/* m = n-k-1              */
	jle	.Lupdate
	leaq	(%r9,%rbp), %rcx	/* &A[k+1][k]             */
.Lscale_loop:
	movsd	(%rcx), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%rcx)
	addq	%rbp, %rcx
	decq	%rdi
	jnz	.Lscale_loop

.Lupdate:
	/* ---- A[i][j] -= A[i][k] * A[k][j] ---- */
	movq	%r12, %rdi
	subq	%rbx, %rdi
	decq	%rdi			/* ncol = n-k-1           */
	jle	.Lk_next
	leaq	1(%rbx), %rsi		/* rsi = i = k+1          */
	cmpq	%r12, %rsi
	jge	.Lk_next
	leaq	(%r9,%rbp), %r8		/* r8 = &A[i][k]          */
.Li_loop:
	vbroadcastsd	(%r8), %ymm4	/* ymm4 = A[i][k]         */
	leaq	8(%r8), %rax		/* rax = &A[i][k+1]       */
	leaq	8(%r9), %r10		/* r10 = &A[k][k+1]       */
	xorl	%ecx, %ecx
	movq	%rdi, %r11
	shrq	$2, %r11
	jz	.Lu_tail
	.p2align	4
.Lu_vec:
	vmovupd	(%r10,%rcx), %ymm1
	vmovupd	(%rax,%rcx), %ymm3
	vmovulpd %ymm4, %ymm1, %ymm2	/* placeholder, replaced below */
	jmp	.Lu_body
	.p2align	4
.Lu_body:
	decq	%r11
	jnz	.Lu_vec
	jmp	.Lu_tail
.Lu_tail:
_NOP_PLACEHOLDER:

	.p2align	4
.Lu_tail_real:
	vmovsd	%xmm3, (%rax,%rcx)

.Li_next:
	addq	%rbp, %r8
	incq	%rsi
	cmpq	%r12, %rsi
	jl	.Li_loop

.Lk_next:
	incq	%rbx
	jmp	.Lk_loop

.Lreturn:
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
