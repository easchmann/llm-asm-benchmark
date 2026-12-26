/* heat3d(tsteps, n, A, B)
 * -------------------------------------------------------------------------
 * A and B are n x n x n arrays of doubles; element (i,j,k) is stored at
 *     ((i * n + j) * n + k)          (the k index is contiguous)
 * Each time step = one interior sweep A -> B followed by one interior sweep
 * B -> A.  Only elements with 1 <= i,j,k <= n-2 are written; all boundary
 * elements of both arrays stay untouched.  A and B do not overlap.
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T), no function calls.
 * Only legacy (non-VEX) SSE2 instructions are used -- 2 doubles per packed
 * operation plus one scalar leftover per row -- so the code runs on every
 * x86-64 CPU (including ones without AVX).  The operations are performed in
 * exactly the order of the C expression, hence the results are bit-identical
 * to a plain C evaluation of it.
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
	movq	%r8, %r9
	imulq	%rsi, %r9		/* r9  = istride = 8*n*n          */
	leaq	-2(%rsi), %r14		/* r14 = m = n-2 (inner extent)   */
	movq	%r8, %r12
	negq	%r12			/* r12 = -jstride                 */
	movq	%r9, %r13
	negq	%r13			/* r13 = -istride                 */
	addq	%rdi, %rdi		/* pending sweeps = 2*tsteps      */

	movupd	.LC1(%rip), %xmm15	/* xmm15 = (0.125, 0.125)         */
	movupd	.LC2(%rip), %xmm14	/* xmm14 = (2.0,   2.0  )         */

	testq	%rdi, %rdi
	jz	.Ldone

	.p2align 4
.Lsweep:
	leaq	(%rdx,%r9,1), %rax
	leaq	8(%rax,%r8,1), %rax	/* rax = &src[1][1][1]            */
	leaq	(%rcx,%r9,1), %rbx
	leaq	8(%rbx,%r8,1), %rbx	/* rbx = &dst[1][1][1]            */

	movq	%r14, %r10		/* i counter = n-2                */

	.p2align 4
.Li:
	movq	%r14, %r11		/* j counter = n-2                */

.Lj:
	movq	%r14, %rsi
	shrq	$1, %rsi		/* nvec = (n-2)/2 pairs           */
	jz	.Lvec_done

	.p2align 4
	/* packed loop: 2 doubles (k, k+1) per iteration */
.Lvec:
	movupd	(%rax), %xmm0		/* centre                         */
	movapd	%xmm0, %xmm1
	mulpd	%xmm14, %xmm1		/* 2.0 * centre                   */

	movupd	(%rax,%r9,1), %xmm2	/* i+1                            */
	subpd	%xmm1, %xmm2		/* i+1 - 2c                       */
	addpd	(%rax,%r13,1), %xmm2	/*      + i-1                      */
	mulpd	%xmm15, %xmm2		/* i-term = 0.125*(...)           */

	movupd	(%rax,%r8,1), %xmm4	/* j+1                            */
	subpd	%xmm1, %xmm4
	addpd	(%rax,%r12,1), %xmm4	/* j-1                            */
	mulpd	%xmm15, %xmm4		/* j-term                         */

	movupd	8(%rax), %xmm6		/* k+1                            */
	subpd	%xmm1, %xmm6
	addpd	-8(%rax), %xmm6		/* k-1                            */
	mulpd	%xmm15, %xmm6		/* k-term                         */

	addpd	%xmm4, %xmm2		/* (i + j)                        */
	addpd	%xmm6, %xmm2		/* (i + j) + k                    */
	addpd	%xmm0, %xmm2		/* ... + centre                   */
	movupd	%xmm2, (%rbx)

	addq	$16, %rax
	addq	$16, %rbx
	decq	%rsi
	jnz	.Lvec

.Lvec_done:
	testb	$1, %r14b		/* ntail = (n-2) & 1              */
	jz	.Ltail_done

	/* scalar leftover: one double (k = n-2) per row */
	movsd	(%rax), %xmm0		/* centre                         */
	movapd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1		/* 2.0 * centre                   */

	movsd	(%rax,%r9,1), %xmm2
	subsd	%xmm1, %xmm2
	addsd	(%rax,%r13,1), %xmm2
	mulsd	%xmm15, %xmm2		/* i-term                         */

	movsd	(%rax,%r8,1), %xmm4
	subsd	%xmm1, %xmm4
	addsd	(%rax,%r12,1), %xmm4
	mulsd	%xmm15, %xmm4		/* j-term                         */

	movsd	8(%rax), %xmm6
	subsd	%xmm1, %xmm6
	addsd	-8(%rax), %xmm6
	mulsd	%xmm15, %xmm6		/* k-term                         */

	addsd	%xmm4, %xmm2
	addsd	%xmm6, %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%rbx)

	addq	$8, %rax
	addq	$8, %rbx

.Ltail_done:
	/* walkers sit on k = n-1 of row j; +2 elements = (i, j+1, 1) */
	addq	$16, %rax
	addq	$16, %rbx
	decq	%r11
	jnz	.Lj

	/* walkers sit on (i, n-1, 1); +2*jstride = (i+1, 1, 1) */
	leaq	(%rax,%r8,2), %rax
	leaq	(%rbx,%r8,2), %rbx
	decq	%r10
	jnz	.Li

	/* swap source and destination for the next sweep */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lsweep

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	4
.LC1:
	.double	0.125
	.double	0.125
.LC2:
	.double	2.0
	.double	2.0

	.section	.note.GNU-stack,"",@progbits
