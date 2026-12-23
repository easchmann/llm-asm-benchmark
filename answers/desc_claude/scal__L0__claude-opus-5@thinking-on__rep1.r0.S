/* call-id: 311330 */
/* void scal(long n, double a, double *x)
 *   rdi = n, xmm0 = a, rsi = x
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Lret                   /* n <= 0 : nothing to do */

	vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */
	xorl	%eax, %eax              /* i = 0 */

	leaq	-16(%rdi), %rdx         /* n - 16 */
	cmpq	%rdx, %rax
	jg	.Ltail4

	.p2align 4
.Lloop16:
	vmulpd	  (%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5
	vmovupd	%ymm2,   (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	vmovupd	%ymm4, 64(%rsi,%rax,8)
	vmovupd	%ymm5, 96(%rsi,%rax,8)
	addq	$16, %rax
	cmpq	%rdx, %rax
	jle	.Lloop16

.Ltail4:
	leaq	-4(%rdi), %rdx          /* n - 4 */
	cmpq	%rdx, %rax
	jg	.Ltail1

	.p2align 4
.Lloop4:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rdx, %rax
	jle	.Lloop4

.Ltail1:
	cmpq	%rdi, %rax
	jge	.Ldone

	.p2align 4
.Lloop1:
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lloop1

.Ldone:
	vzeroupper
.Lret:
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
