/* jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register allocation (after prologue):
 *   r8  = remaining time steps
 *   r9  = count   = n-2            (number of interior points per row)
 *   rbp = count & -4               (4-wide vector trip count)
 *   r10 = stride  = n*8            (bytes per row)
 *   rdi = -stride
 *   r12 = A, r13 = B
 *   r11 = remaining rows, r14 = src row ptr, r15 = dst row ptr
 *   rax/rbx/rcx/rdx/rsi = scratch inside the row loop
 *   ymm15 = broadcast 0.2
 *
 * Summation order matches the reference exactly:
 *   center + (j-1) + (j+1) + (i+1) + (i-1), then * 0.2
 */

	.section	.rodata
	.align	8
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

/* One full sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]
 *                                  +src[i+1][j]+src[i-1][j]) */
.macro	SWEEP	src, dst
	mov	\src, %r14
	add	%r10, %r14		/* src row i, i = 1 */
	mov	\dst, %r15
	add	%r10, %r15		/* dst row i, i = 1 */
	mov	%r9, %r11		/* n-2 interior rows ( >= 1 ) */

	.p2align 4
.Lrow\@:
	lea	8(%r14), %rax		/* &src[i][1] */
	lea	8(%r15), %rdx		/* &dst[i][1] */
	mov	%r9, %rsi
	and	$-8, %rsi
	lea	(%rax,%rsi,8), %rsi	/* end of 8-wide part */
	lea	(%rax,%rbp,8), %rcx	/* end of 4-wide part */
	lea	(%rax,%r9,8), %rbx	/* end of row          */

	cmp	%rsi, %rax
	jae	.Lp4\@

	.p2align 4
.Lv8\@:
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1
	vaddpd	-8(%rax), %ymm0, %ymm0
	vaddpd	24(%rax), %ymm1, %ymm1
	vaddpd	8(%rax), %ymm0, %ymm0
	vaddpd	40(%rax), %ymm1, %ymm1
	vaddpd	(%rax,%r10), %ymm0, %ymm0
	vaddpd	32(%rax,%r10), %ymm1, %ymm1
	vaddpd	(%rax,%rdi), %ymm0, %ymm0
	vaddpd	32(%rax,%rdi), %ymm1, %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	add	$64, %rax
	add	$64, %rdx
	cmp	%rsi, %rax
	jb	.Lv8\@

.Lp4\@:
	cmp	%rcx, %rax
	jae	.Lp1\@

	.p2align 4
.Lv4\@:
	vmovupd	(%rax), %ymm0
	vaddpd	-8(%rax), %ymm0, %ymm0
	vaddpd	8(%rax), %ymm0, %ymm0
	vaddpd	(%rax,%r10), %ymm0, %ymm0
	vaddpd	(%rax,%rdi), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	add	$32, %rax
	add	$32, %rdx
	cmp	%rcx, %rax
	jb	.Lv4\@

.Lp1\@:
	cmp	%rbx, %rax
	jae	.Ldone\@

	.p2align 4
.Lsc\@:
	vmovsd	(%rax), %xmm0
	vaddsd	-8(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	(%rax,%r10), %xmm0, %xmm0
	vaddsd	(%rax,%rdi), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	add	$8, %rax
	add	$8, %rdx
	cmp	%rbx, %rax
	jb	.Lsc\@

.Ldone\@:
	add	%r10, %r14
	add	%r10, %r15
	dec	%r11
	jnz	.Lrow\@
.endm

jacobi2d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r8		/* tsteps */
	mov	%rdx, %r12		/* A */
	mov	%rcx, %r13		/* B */

	lea	0(,%rsi,8), %r10	/* stride in bytes */
	mov	%r10, %rdi
	neg	%rdi			/* -stride */

	mov	%rsi, %r9
	sub	$2, %r9			/* count = n-2 >= 1 */
	mov	%r9, %rbp
	and	$-4, %rbp		/* 4-wide trip count */

	vbroadcastsd	.LC0(%rip), %ymm15

	test	%r8, %r8
	jle	.Lexit

	.p2align 4
.Ltime:
	SWEEP	%r12, %r13		/* A -> B */
	SWEEP	%r13, %r12		/* B -> A */
	dec	%r8
	jnz	.Ltime

.Lexit:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
