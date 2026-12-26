/* heat3d(tsteps, n, A, B)
 * ------------------------------------------------------------------------
 * A and B are n x n x n arrays of doubles.  Element (i,j,k) is stored at
 *     ((i * n + j) * n + k)          -- k is the contiguous (fastest) index
 *
 * One time step = one interior sweep A -> B followed by one interior sweep
 * B -> A:
 *
 *    B[i,j,k] = 0.125*( A[i+1] - 2*A[i,j,k] + A[i-1] )
 *             + 0.125*( A[j+1] - 2*A[i,j,k] + A[j-1] )
 *             + 0.125*( A[k+1] - 2*A[i,j,k] + A[k-1] )
 *             + A[i,j,k]                (1 <= i,j,k <= n-2)
 *
 * and the same expression with A and B exchanged.  Only the interior
 * (1..n-2 in each dimension) is written; the boundary shells of both arrays
 * are never stored to, and all reads stay inside the arrays (k-1 .. k+1
 * with k in [1,n-2] is [0,n-1], j+/-1 in [0,n-1], i+/-1 in [0,n-1]).
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T).  The inner loop uses
 * AVX (4 doubles per vector, unaligned loads/stores) and there is a scalar
 * tail of 0..3 elements per row.  No function calls, no AVX-512.
 */

	.text
	.p2align 4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* on entry: rdi = tsteps, rsi = n, rdx = A (first source), rcx = B */

	leaq	0(,%rsi,8), %r8		/* r8  = jstride = 8*n            */
	movq	%rsi, %r9
	imulq	%r8, %r9		/* r9  = istride = 8*n*n          */
	leaq	-2(%rsi), %r14		/* r14 = m = n-2 (extent of loops)*/
	movq	%r8, %r12
	negq	%r12			/* r12 = -jstride                 */
	movq	%r9, %r13
	negq	%r13			/* r13 = -istride                 */
	leaq	(%rdi,%rdi), %rdi	/* number of sweeps = 2 * tsteps  */

	vbroadcastsd .LC1(%rip), %ymm15	/* ymm15 = 0.125 (4 lanes)        */
	vbroadcastsd .LC2(%rip), %ymm14	/* ymm14 = 2.0   (4 lanes)        */

	testq	%rdi, %rdi
	jz	.Ldone

	.p2align 4
.Lsweep:
	leaq	(%rdx,%r9,1), %rax
	addq	%r8, %rax
	addq	$8, %rax		/* rax = &src[1][1][1]            */
	leaq	(%rcx,%r9,1), %rbx
	addq	%r8, %rbx
	addq	$8, %rbx		/* rbx = &dst[1][1][1]            */

	movq	%r14, %r10		/* i counter = n-2                */

	.p2align 4
.Li:
	movq	%r14, %r11		/* j counter = n-2                */

.Lj:
	movq	%r14, %rsi
	shrq	$2, %rsi		/* nvec = (n-2) >> 2 (4 els. each)*/
	testq	%rsi, %rsi
	jz	.Lvec_done

	.p2align 4
.Lvec:
	/* k, k+1, k+2, k+3 of row (i,j) */
	vmovupd	(%rax), %ymm0		/* centre                         */
	vmulpd	%ymm14, %ymm0, %ymm1	/* 2.0 * centre                   */

	vmovupd	(%rax,%r9,1), %ymm2	/* i+1                            */
	vsubpd	%ymm1, %ymm2, %ymm2	/* i+1 - 2c                       */
	vaddpd	(%rax,%r13,1), %ymm2, %ymm2	/*      + i-1                */
	vmulpd	%ymm15, %ymm2, %ymm2	/* i-term                         */

	vmovupd	(%rax,%r8,1), %ymm4	/* j+1                            */
	vsubpd	%ymm1, %ymm4, %ymm4
	vaddpd	(%rax,%r12,1), %ymm4, %ymm4	/* j-1                      */
	vmulpd	%ymm15, %ymm4, %ymm4	/* j-term                         */

	vmovupd	8(%rax), %ymm6		/* k+1                            */
	vsubpd	%ymm1, %ymm6, %ymm6
	vaddpd	-8(%rax), %ymm6, %ymm6	/* k-1                            */
	vmulpd	%ymm15, %ymm6, %ymm6	/* k-term                         */

	vaddpd	%ymm4, %ymm2, %ymm2	/* (i-term + j-term)              */
	vaddpd	%ymm6, %ymm2, %ymm2	/*          + k-term              */
	vaddpd	%ymm0, %ymm2, %ymm2	/*          + centre              */
	vmovupd	%ymm2, (%rbx)

	addq	$32, %rax
	addq	$32, %rbx
	decq	%rsi
	jnz	.Lvec

.Lvec_done:
	movq	%r14, %rsi
	andq	$3, %rsi		/* ntail = (n-2) & 3              */
	testq	%rsi, %rsi
	jz	.Ltail_done

	.p2align 4
.Ltail:
	/* one leftover double at a time */
	vmovsd	(%rax), %xmm0		/* centre                         */
	vmulsd	%xmm14, %xmm0, %xmm1	/* 2.0 * centre                   */

	vmovsd	(%rax,%r9,1), %xmm2	/* i+1                            */
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rax,%r13,1), %xmm2, %xmm2	/* i-1                      */
	vmulsd	%xmm15, %xmm2, %xmm2	/* i-term                         */

	vmovsd	(%rax,%r8,1), %xmm4	/* j+1                            */
	vsubsd	%xmm1, %xmm4, %xmm4
	vaddsd	(%rax,%r12,1), %xmm4, %xmm4	/* j-1                      */
	vmulsd	%xmm15, %xmm4, %xmm4	/* j-term                         */

	vmovsd	8(%rax), %xmm6		/* k+1                            */
	vsubsd	%xmm1, %xmm6, %xmm6
	vaddsd	-8(%rax), %xmm6, %xmm6	/* k-1                            */
	vmulsd	%xmm15, %xmm6, %xmm6	/* k-term                         */

	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx)

	addq	$8, %rax
	addq	$8, %rbx
	decq	%rsi
	jnz	.Ltail

.Ltail_done:
	/* after a row the walkers sit on k = n-1; 2 elements further is the
	   first interior element of the next row, (i, j+1, 1).            */
	addq	$16, %rax
	addq	$16, %rbx
	decq	%r11
	jnz	.Lj

	/* after a plane the walkers sit on (i, n-1, 1); 2 rows further is
	   the first interior element of the next plane, (i+1, 1, 1).      */
	leaq	(%rax,%r8,2), %rax
	leaq	(%rbx,%r8,2), %rbx
	decq	%r10
	jnz	.Li

	/* next sweep reads what the previous one wrote */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lsweep

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.LC1:
	.double	0.125
.LC2:
	.double	2.0

	.section	.note.GNU-stack,"",@progbits
