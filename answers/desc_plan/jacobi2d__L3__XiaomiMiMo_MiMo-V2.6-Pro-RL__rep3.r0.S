/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n, row-major (element (i,j) = base[i*8n + 8j]).
 * For each of tsteps repetitions:
 *   B_interior <- 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A_interior <- same, using B
 * Borders of both arrays are left untouched.
 *
 * VEX-encoded SSE2/AVX/AVX2 only. No calls, no AVX-512, no FMA.
 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	/* ---- prologue: save callee-saved registers ---- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---- persistent state ---- */
	movq	%rdi, %rbx		/* %rbx = tsteps               */
	movq	%rsi, %r12		/* %r12 = n                    */
	movq	%rdx, %r14		/* %r14 = src = A              */
	movq	%rcx, %r15		/* %r15 = dst = B              */

	/* ---- guards (contract: tsteps >= 1, n >= 3) ---- */
	cmpq	$1, %rbx
	jl	.Ldone			/* nothing to do for tsteps<1  */
	cmpq	$3, %r12
	jl	.Ldone			/* no interior points if n<3   */

	leaq	(,%r12,8), %r13		/* %r13 = row pitch = 8*n      */
	vbroadcastsd	.Lc02(%rip), %ymm15	/* lanes all hold 0.2  */

	/* ---- time-step loop: 2 sweeps per step ---- */
.Ltloop:
	xorl	%ebp, %ebp		/* phase counter p = 0,1       */

.Lphase:
	/* row base pointers for this sweep (all point at column 1) */
	leaq	8(%r14), %r8		/* up   = &src[0][1]           */
	leaq	8(%r14,%r13), %r9	/* cen  = &src[1][1]           */
	leaq	8(%r14,%r13,2), %r10	/* down = &src[2][1]           */
	leaq	8(%r15,%r13), %r11	/* out  = &dst[1][1]           */

	leaq	-2(%r12), %rdi		/* %rdi = number of rows = n-2 */
	testq	%rdi, %rdi
	jle	.Lsweepdone		/* (cannot happen for n>=3)    */

	/* ---- row loop: i = 1 .. n-2 ---- */
.Lrow:
	leaq	-2(%r12), %rdx		/* m = n-2 interior columns    */
	movq	%rdx, %rsi
	shrq	$2, %rsi		/* %rsi = v = m >> 2           */
	andl	$3, %edx		/* %rdx = t = m & 3 (hi bits 0)*/
	xorl	%eax, %eax		/* byte offset o = 0           */

	testq	%rsi, %rsi
	je	.Ltail

	/* ---- AVX2 kernel: 4 interior columns per iteration ---- */
.Lvec:
	vmovupd	(%r9,%rax), %ymm0	 /* acc = centre                    */
	vaddpd	-8(%r9,%rax), %ymm0, %ymm0	/* acc += left             */
	vaddpd	8(%r9,%rax), %ymm0, %ymm0	/* acc += right            */
	vaddpd	(%r8,%rax), %ymm0, %ymm0	/* acc += up               */
	vaddpd	(%r10,%rax), %ymm0, %ymm0	/* acc += down             */
	vmulpd	%ymm15, %ymm0, %ymm0	 /* acc *= 0.2                      */
	vmovupd	%ymm0, (%r11,%rax)	 /* store to dst[i][j..j+3]         */
	addq	$32, %rax
	decq	%rsi
	jnz	.Lvec

	/* ---- scalar tail: m & 3 columns ---- */
.Ltail:
	testq	%rdx, %rdx
	je	.Lrowdone

.Lscal:
	vmovsd	(%r9,%rax), %xmm0	 /* acc = centre                    */
	vaddsd	-8(%r9,%rax), %xmm0, %xmm0	/* acc += left             */
	vaddsd	8(%r9,%rax), %xmm0, %xmm0	/* acc += right            */
	vaddsd	(%r8,%rax), %xmm0, %xmm0	/* acc += up               */
	vaddsd	(%r10,%rax), %xmm0, %xmm0	/* acc += down             */
	vmulsd	%xmm15, %xmm0, %xmm0	 /* acc *= 0.2                      */
	vmovsd	%xmm0, (%r11,%rax)	 /* store to dst[i][j]              */
	addq	$8, %rax
	decq	%rdx
	jnz	.Lscal

.Lrowdone:
	addq	%r13, %r8		/* advance all four rows one line  */
	addq	%r13, %r9
	addq	%r13, %r10
	addq	%r13, %r11
	decq	%rdi
	jnz	.Lrow

.Lsweepdone:
	xchg	%r14, %r15		/* swap src and dst                */
	incl	%ebp
	cmpl	$2, %ebp
	jl	.Lphase			/* second sweep: B -> A            */

	decq	%rbx
	jnz	.Ltloop

	/* ---- epilogue ---- */
.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align	32
.Lc02:
	.quad	0x3FC999999999999A		/* double 0.2 */

	.section .note.GNU-stack,"",@progbits
