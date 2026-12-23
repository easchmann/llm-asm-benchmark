	.file	"heat3d.s"

/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n*n*n arrays, element (i,j,k) at ((i*n)+j)*n + k (k fastest).
 *
 * One sweep (src -> dst) for every interior point 1 <= i,j,k <= n-2:
 *
 *   dst = src[i,j,k]
 *         + 0.125*( src[i+1,j,k] - 2*src[i,j,k] + src[i-1,j,k] )
 *         + 0.125*( src[i,j+1,k] - 2*src[i,j,k] + src[i,j-1,k] )
 *         + 0.125*( src[i,j,k+1] - 2*src[i,j,k] + src[i,j,k-1] )
 *
 * Evaluated exactly in the order written above (left to right), so the
 * rounding behaviour matches the plain C expression.
 *
 * Two sweeps per time step (A -> B, then B -> A).  The single copy of the
 * loop code is used for both directions: the src/dst pointer registers are
 * swapped after every sweep, and 2*tsteps sweeps are executed in total.
 *
 * Vectorised over the innermost index k with 256-bit AVX; the neighbours
 * needed at the same k are reached with the scaled-index addressing mode
 * (base = src cursor, index = +i/j stride or its negation).
 *
 * Register allocation:
 *   rbx  = n
 *   r12  =  i stride (n*n*8)      r9  = -i stride
 *   r13  =  j stride (n*8)        r10 = -j stride
 *   r14  = src base               r15 = dst base
 *   rbp  = number of sweeps left (2*tsteps)
 *   r11  = i loop counter         rsi = j loop counter
 *   rdi  = src row start (k=0)    rax = dst row start (k=0)
 *   rcx  = src cursor (k)         rdx = dst cursor (k)
 *   r8   = interior k elements left in the current row
 *   ymm8 = 0.125 broadcast
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
	.align	16
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx		/* n                       */
	movq	%rdx, %r14		/* src = A                 */
	movq	%rcx, %r15		/* dst = B                 */
	leaq	(%rdi,%rdi), %rbp	/* 2*tsteps sweeps total   */

	movq	%rbx, %r12
	imulq	%rbx, %r12		/* n*n                     */
	leaq	(,%r12,8), %r12		/* m stride = n*n*8 bytes  */
	leaq	(,%rbx,8), %r13		/* j stride = n*8   bytes  */
	movq	%r12, %r9
	negq	%r9			/* -i stride               */
	movq	%r13, %r10
	negq	%r10			/* -j stride               */

	vbroadcastsd	.LC0(%rip), %ymm8	/* 0.125 in every lane */

/* ------------------------ one sweep ------------------------ */
7:
	movq	%rbx, %r11
	subq	$2, %r11		/* n-2 rows in i           */

	leaq	(%r14,%r12,1), %rdi	/* src row start of (i,1)  */
	addq	%r13, %rdi
	leaq	(%r15,%r12,1), %rax	/* dst row start of (i,1)  */
	addq	%r13, %rax

1:	movq	%rbx, %rsi
	subq	$2, %rsi		/* n-2 rows in j           */

2:	movq	%rbx, %r8
	subq	$2, %r8			/* n-2 interior k values   */
	leaq	8(%rdi), %rcx		/* src cursor at k = 1     */
	leaq	8(%rax), %rdx		/* dst cursor at k = 1     */

	cmpq	$4, %r8			/* enough for a full vector? */
	jb	4f

	.p2align 4
3:	/* ---- 4 k values at a time ---- */
	vmovupd	(%rcx), %ymm0		/* C   = src[k]    */
	vmovupd	(%rcx,%r12,1), %ymm1	/* i+1             */
	vmovupd	(%rcx,%r9,1), %ymm2	/* i-1             */
	vmovupd	(%rcx,%r13,1), %ymm3	/* j+1             */
	vmovupd	(%rcx,%r10,1), %ymm4	/* j-1             */
	vmovupd	8(%rcx), %ymm5		/* k+1             */
	vmovupd	-8(%rcx), %ymm6		/* k-1             */

	vaddpd	%ymm0, %ymm0, %ymm7	/* 2*C             */
	vsubpd	%ymm7, %ymm1, %ymm1	/* (i+1) - 2*C     */
	vaddpd	%ymm2, %ymm1, %ymm1	/* d_i             */
	vmulpd	%ymm8, %ymm1, %ymm1	/* 0.125*d_i       */
	vaddpd	%ymm1, %ymm0, %ymm0	/* C + 0.125*d_i   */

	vsubpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm8, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vsubpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	%ymm0, (%rdx)
	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jae	3b

4:	testq	%r8, %r8		/* scalar tail (0..3 left) */
	jz	5f

	.p2align 4
6:	vmovsd	(%rcx), %xmm0		/* C   */
	vmovsd	(%rcx,%r12,1), %xmm1	/* i+1 */
	vmovsd	(%rcx,%r9,1), %xmm2	/* i-1 */
	vmovsd	(%rcx,%r13,1), %xmm3	/* j+1 */
	vmovsd	(%rcx,%r10,1), %xmm4	/* j-1 */
	vmovsd	8(%rcx), %xmm5		/* k+1 */
	vmovsd	-8(%rcx), %xmm6		/* k-1 */

	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	vmovsd	%xmm0, (%rdx)
	addq	$8, %rcx
	addq	$8, %rdx
	decq	%r8
	jnz	6b

5:	addq	%r13, %rdi		/* next j: same i, j+1 */
	addq	%r13, %rax
	decq	%rsi
	jnz	2b

	/* after (n-2) j steps the cursor is on row (i,n-1);
	   row (i+1,1) is two j strides further on.          */
	leaq	(%rdi,%r13,2), %rdi
	leaq	(%rax,%r13,2), %rax
	decq	%r11
	jnz	1b

	xchgq	%r14, %r15		/* swap src and dst        */
	decq	%rbp			/* 2*tsteps sweeps done?   */
	jnz	7b

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:
	.double	0.125
