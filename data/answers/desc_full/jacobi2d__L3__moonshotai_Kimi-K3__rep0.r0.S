	.file	"jacobi2d.S"

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Each time step is two identical stencil passes (A -> B, then B -> A),
 * so the code runs 2*tsteps passes, swapping the source/destination
 * pointers after each pass.
 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r8		/* r8  = src  (starts as A) */
	movq	%rcx, %r9		/* r9  = dst  (starts as B) */
	leaq	(%rdi,%rdi), %rbx	/* rbx = 2*tsteps passes remaining */
	leaq	(,%rsi,8), %r12		/* r12 = row stride in bytes (8*n) */
	leaq	-1(%rsi), %r13		/* r13 = n-1 (loop bounds: j,i < n-1) */
	leaq	-2(%rsi), %r14
	shrq	$2, %r14
	leaq	1(,%r14,4), %r14	/* r14 = 1 + 4*((n-2)/4): j limit for vectors */

	vbroadcastsd	.LC02(%rip), %ymm15	/* 0.2 in all lanes */

.Lpass:
	leaq	(%r8,%r12), %r10	/* r10 = &src[1][0] */
	leaq	(%r9,%r12), %r11	/* r11 = &dst[1][0] */
	movl	$1, %r15d		/* i = 1 */

.Lrow:
	movq	%r10, %rcx
	subq	%r12, %rcx		/* rcx = &src[i-1][0] (up row)    */
	leaq	(%r10,%r12), %rdx	/* rdx = &src[i+1][0] (down row)  */

	movl	$1, %eax		/* j = 1 */
	cmpq	%r14, %rax
	jae	.Lscalar_entry

	/* vectorised loop: 4 doubles per iteration */
.Lvec:
	vmovupd	(%rcx,%rax,8), %ymm0	/* up     */
	vmovupd	(%rdx,%rax,8), %ymm1	/* down   */
	vmovupd	-8(%r10,%rax,8), %ymm2	/* left   */
	vmovupd	(%r10,%rax,8), %ymm3	/* center */
	vmovupd	8(%r10,%rax,8), %ymm4	/* right  */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0	/* 0.2 * sum */
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r14, %rax
	jb	.Lvec

.Lscalar_entry:
	cmpq	%r13, %rax
	jae	.Lrow_next

	/* scalar remainder loop */
.Lscalar:
	vmovsd	(%rcx,%rax,8), %xmm0	/* up     */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	/* down   */
	vaddsd	-8(%r10,%rax,8), %xmm0, %xmm0	/* left   */
	vaddsd	(%r10,%rax,8), %xmm0, %xmm0	/* center */
	vaddsd	8(%r10,%rax,8), %xmm0, %xmm0	/* right  */
	vmulsd	%xmm15, %xmm0, %xmm0	/* 0.2 * sum */
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%r13, %rax
	jb	.Lscalar

.Lrow_next:
	addq	%r12, %r10		/* next src row */
	addq	%r12, %r11		/* next dst row */
	incq	%r15
	cmpq	%r13, %r15		/* i < n-1 ? */
	jb	.Lrow

	/* swap src and dst for the next pass */
	movq	%r8, %rax
	movq	%r9, %r8
	movq	%rax, %r9

	decq	%rbx
	jnz	.Lpass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.LC02:
	.quad	0x3FC999999999999A	/* 0.2 */

	.section	.note.GNU-stack,"",@progbits
