	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
	.p2align	4

/* double dot(long n, const double *x, const double *y)   (System V AMD64)
 * %rdi = n, %rsi = x, %rdy = y, return value in %xmm0            */
dot:
	xorpd	%xmm0, %xmm0            /* s = 0.0                          */
	xorl	%ecx, %ecx              /* i = 0                            */

	.p2align	4
.Lloop:
	movsd	(%rsi,%rcx,8), %xmm1    /* xmm1 = x[i]                      */
	mulsd	(%rdx,%rcx,8), %xmm1    /* xmm1 = x[i] * y[i]               */
	addsd	%xmm1, %xmm0            /* s = s + x[i] * y[i]              */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
