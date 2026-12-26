/* heat3d: 3-D 7-point Jacobi-style stencil (PolyBench heat-3d)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The arithmetic is performed in exactly the order written in the
 * reference formula:
 *
 *   t  = A[i][j][k]
 *   t += 0.125*((A[i+1][j][k] - 2*A[i][j][k]) + A[i-1][j][k])
 *   t += 0.125*((A[i][j+1][k] - 2*A[i][j][k]) + A[i][j-1][k])
 *   t += 0.125*((A[i][j][k+1] - 2*A[i][j][k]) + A[i][j][k-1])
 *
 * so vector and scalar paths produce bit-identical results.
 *
 * Register usage (whole function):
 *   rbx = vend2 = (n-1)*8 - 64   (last byte offset usable by 8-wide block)
 *   r8  = end   = (n-1)*8        (exclusive byte offset of k loop)
 *   r9  = vend  = (n-1)*8 - 32   (last byte offset usable by 4-wide block)
 *   r12 = n*8        (j stride, bytes)
 *   r13 = n*n*8      (i stride, bytes)
 *   r14 = src base, r15 = dst base
 *   ymm7 = { 0.125, 0.125, 0.125, 0.125 }
 *   rbp = j counter
 *   [rsp+ 0] = remaining time steps
 *   [rsp+ 8] = src + i*istride
 *   [rsp+16] = dst + i*istride
 *   [rsp+24] = i counter
 *   [rsp+32] = n-2
 */

	.section .rodata
	.align 8
.LC_eighth:
	.quad	0x3fc0000000000000		/* 0.125 */

	.text
	.globl	heat3d
	.type	heat3d, @function

/* ------------------------------------------------------------------ */
/* One full sweep:  dst[interior] <- stencil(src)                     */
/* ------------------------------------------------------------------ */
.macro SWEEP
	mov	%r14, %rax
	add	%r13, %rax
	mov	%rax, 8(%rsp)			/* psrc_i = src + istride (i=1) */
	mov	%r15, %rax
	add	%r13, %rax
	mov	%rax, 16(%rsp)			/* pdst_i = dst + istride       */
	mov	32(%rsp), %rax
	mov	%rax, 24(%rsp)			/* i counter = n-2              */

.Li\@:
	/* set up the six streaming pointers for j = 1 */
	mov	8(%rsp), %rax
	add	%r12, %rax			/* center  : &src[i][1][0]   */
	lea	(%rax,%r13,1), %rcx		/* i+1                       */
	mov	%rax, %rdx
	sub	%r13, %rdx			/* i-1                       */
	lea	(%rax,%r12,1), %rsi		/* j+1                       */
	mov	%rax, %rdi
	sub	%r12, %rdi			/* j-1                       */
	mov	16(%rsp), %r10
	add	%r12, %r10			/* &dst[i][1][0]             */
	mov	32(%rsp), %rbp			/* j counter = n-2           */

.Lj\@:
	mov	$8, %r11			/* k = 1 -> byte offset 8    */
	cmp	%rbx, %r11
	jg	.Lv1c\@

	/* ---- 8 doubles per iteration ---------------------------- */
.Lu2\@:
	vmovupd	(%rax,%r11), %ymm0
	vmovupd	32(%rax,%r11), %ymm8
	vaddpd	%ymm0, %ymm0, %ymm1		/* 2*center */
	vaddpd	%ymm8, %ymm8, %ymm9

	vmovupd	(%rcx,%r11), %ymm2
	vmovupd	32(%rcx,%r11), %ymm10
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm9, %ymm10, %ymm10
	vaddpd	(%rdx,%r11), %ymm2, %ymm2
	vaddpd	32(%rdx,%r11), %ymm10, %ymm10
	vmulpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm10, %ymm10
	vaddpd	%ymm2, %ymm0, %ymm3
	vaddpd	%ymm10, %ymm8, %ymm11

	vmovupd	(%rsi,%r11), %ymm2
	vmovupd	32(%rsi,%r11), %ymm10
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm9, %ymm10, %ymm10
	vaddpd	(%rdi,%r11), %ymm2, %ymm2
	vaddpd	32(%rdi,%r11), %ymm10, %ymm10
	vmulpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm10, %ymm10
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm10, %ymm11, %ymm11

	vmovupd	8(%rax,%r11), %ymm2
	vmovupd	40(%rax,%r11), %ymm10
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm9, %ymm10, %ymm10
	vaddpd	-8(%rax,%r11), %ymm2, %ymm2
	vaddpd	24(%rax,%r11), %ymm10, %ymm10
	vmulpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm10, %ymm10
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm10, %ymm11, %ymm11

	vmovupd	%ymm3, (%r10,%r11)
	vmovupd	%ymm11, 32(%r10,%r11)

	add	$64, %r11
	cmp	%rbx, %r11
	jle	.Lu2\@

.Lv1c\@:
	cmp	%r9, %r11
	jg	.Lsc0\@

	/* ---- 4 doubles per iteration ---------------------------- */
.Lv1\@:
	vmovupd	(%rax,%r11), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	vmovupd	(%rcx,%r11), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%r11), %ymm2, %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm3

	vmovupd	(%rsi,%r11), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdi,%r11), %ymm2, %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3

	vmovupd	8(%rax,%r11), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	-8(%rax,%r11), %ymm2, %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3

	vmovupd	%ymm3, (%r10,%r11)

	add	$32, %r11
	cmp	%r9, %r11
	jle	.Lv1\@

.Lsc0\@:
	cmp	%r8, %r11
	jge	.Ljd\@

	/* ---- scalar remainder ----------------------------------- */
.Lsc\@:
	vmovsd	(%rax,%r11), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	vmovsd	(%rcx,%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdx,%r11), %xmm2, %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm3

	vmovsd	(%rsi,%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%r11), %xmm2, %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3

	vmovsd	8(%rax,%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%rax,%r11), %xmm2, %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3

	vmovsd	%xmm3, (%r10,%r11)

	add	$8, %r11
	cmp	%r8, %r11
	jl	.Lsc\@

.Ljd\@:
	/* advance all pointers to the next j */
	add	%r12, %rax
	add	%r12, %rcx
	add	%r12, %rdx
	add	%r12, %rsi
	add	%r12, %rdi
	add	%r12, %r10
	dec	%rbp
	jnz	.Lj\@

	/* advance to the next i */
	mov	8(%rsp), %rax
	add	%r13, %rax
	mov	%rax, 8(%rsp)
	mov	16(%rsp), %rax
	add	%r13, %rax
	mov	%rax, 16(%rsp)
	decq	24(%rsp)
	jnz	.Li\@
.endm

/* ------------------------------------------------------------------ */
heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp

	mov	%rdi, (%rsp)			/* tsteps                      */
	mov	%rdx, %r14			/* A                           */
	mov	%rcx, %r15			/* B                           */

	mov	%rsi, %rbx			/* n                           */
	lea	0(,%rbx,8), %r12		/* jstride = n*8               */
	mov	%rbx, %rax
	imul	%rbx, %rax			/* n*n                         */
	shl	$3, %rax
	mov	%rax, %r13			/* istride = n*n*8             */
	lea	-2(%rbx), %rax
	mov	%rax, 32(%rsp)			/* n-2                         */

	lea	-8(%r12), %r8			/* end   = (n-1)*8             */
	lea	-32(%r8), %r9			/* vend  = end-32              */
	lea	-64(%r8), %rbx			/* vend2 = end-64 (n dead now) */

	vbroadcastsd	.LC_eighth(%rip), %ymm7

.Ltloop:
	SWEEP					/* B <- f(A) */
	xchg	%r14, %r15
	SWEEP					/* A <- f(B) */
	xchg	%r14, %r15
	decq	(%rsp)
	jnz	.Ltloop

	vzeroupper
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
