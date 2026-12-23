/* jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * repeat tsteps times:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i,j <= n-2
 *
 * SysV AMD64:  rdi=tsteps  rsi=n  rdx=A  rcx=B
 *
 * Register usage inside a sweep:
 *   rax = i          rbx = j          r8  = n*8 (row stride in bytes)
 *   r9  = n-2        r10 = &src[i][0] r11 = &dst[i][0]
 *   r12 = remaining j count           r13 = &src[i+1][0]  r14 = &src[i-1][0]
 *   ymm15 = broadcast 0.2
 */

	.text

/* ---------------------------------------------------------------
 * One full sweep:  \src -> \dst  (interior points only)
 * The summation order is kept exactly as specified:
 *   ((((c + left) + right) + down) + up) * 0.2
 * --------------------------------------------------------------- */
.macro	SWEEP src, dst
	movq	$1, %rax			/* i = 1                      */
	movq	\src, %r10
	addq	%r8, %r10			/* p = src + row 1            */
	movq	\dst, %r11
	addq	%r8, %r11			/* q = dst + row 1            */

.Lrow\@:
	leaq	(%r10,%r8,1), %r13		/* down = p + stride          */
	movq	%r10, %r14
	subq	%r8, %r14			/* up   = p - stride          */
	movq	$1, %rbx			/* j = 1                      */
	movq	%r9, %r12			/* remaining = n-2            */

	/* ---- 8 doubles per iteration ---- */
.L8\@:
	cmpq	$8, %r12
	jl	.L4\@
	vmovupd	(%r10,%rbx,8), %ymm0
	vmovupd	32(%r10,%rbx,8), %ymm1
	vaddpd	-8(%r10,%rbx,8), %ymm0, %ymm0
	vaddpd	24(%r10,%rbx,8), %ymm1, %ymm1
	vaddpd	8(%r10,%rbx,8), %ymm0, %ymm0
	vaddpd	40(%r10,%rbx,8), %ymm1, %ymm1
	vaddpd	(%r13,%rbx,8), %ymm0, %ymm0
	vaddpd	32(%r13,%rbx,8), %ymm1, %ymm1
	vaddpd	(%r14,%rbx,8), %ymm0, %ymm0
	vaddpd	32(%r14,%rbx,8), %ymm1, %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r11,%rbx,8)
	vmovupd	%ymm1, 32(%r11,%rbx,8)
	addq	$8, %rbx
	subq	$8, %r12
	jmp	.L8\@

	/* ---- 4 doubles per iteration ---- */
.L4\@:
	cmpq	$4, %r12
	jl	.Lrem\@
	vmovupd	(%r10,%rbx,8), %ymm0
	vaddpd	-8(%r10,%rbx,8), %ymm0, %ymm0
	vaddpd	8(%r10,%rbx,8), %ymm0, %ymm0
	vaddpd	(%r13,%rbx,8), %ymm0, %ymm0
	vaddpd	(%r14,%rbx,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rbx,8)
	addq	$4, %rbx
	subq	$4, %r12

	/* ---- scalar tail ---- */
.Lrem\@:
	testq	%r12, %r12
	jz	.Lnext\@
.Ls\@:
	vmovsd	(%r10,%rbx,8), %xmm0
	vaddsd	-8(%r10,%rbx,8), %xmm0, %xmm0
	vaddsd	8(%r10,%rbx,8), %xmm0, %xmm0
	vaddsd	(%r13,%rbx,8), %xmm0, %xmm0
	vaddsd	(%r14,%rbx,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rbx,8)
	addq	$1, %rbx
	subq	$1, %r12
	jnz	.Ls\@

.Lnext\@:
	addq	%r8, %r10
	addq	%r8, %r11
	addq	$1, %rax
	cmpq	%r9, %rax			/* while i <= n-2             */
	jle	.Lrow\@
.endm


	.globl	jacobi2d
	.type	jacobi2d, @function
	.align	16
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r8
	shlq	$3, %r8				/* stride = n*8 bytes         */
	leaq	-2(%rsi), %r9			/* m = n-2 interior points    */
	testq	%r9, %r9
	jle	.Lout
	testq	%rdi, %rdi
	jle	.Lout

	vbroadcastsd	.Lconst02(%rip), %ymm15

	.align	16
.Ltloop:
	SWEEP	%rdx, %rcx			/* A -> B                     */
	SWEEP	%rcx, %rdx			/* B -> A                     */
	subq	$1, %rdi
	jnz	.Ltloop

.Lout:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align	8
.Lconst02:
	.quad	0x3fc999999999999a		/* 0.2 (nearest double)       */

	.section .note.GNU-stack,"",@progbits
