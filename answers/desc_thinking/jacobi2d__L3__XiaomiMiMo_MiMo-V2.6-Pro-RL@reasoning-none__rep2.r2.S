	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

/* System V ABI:
   rdi = tsteps (long)   - number of time steps
   rsi = n      (long)   - matrix dimension
   rdx = A      (double*) - first matrix (row-major n x n)
   rcx = B      (double*) - second matrix (row-major n x n)
*/
jacobi2d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$64, %rsp

	/* rsp == rbp-104 now; reserved slots above rsp */
	movq	%rdi, -48(%rbp)		/* tsteps */
	movq	%rsi, -56(%rbp)		/* n      */
	movq	%rdx, -64(%rbp)		/* A      */
	movq	%rcx, -72(%rbp)		/* B      */

	movq	%rsi, %r12		/* r12 = n                */
	leaq	-1(%rsi), %r15		/* r15 = n-1 (loop limit) */
	movq	%rsi, %r13
	salq	$3, %r13		/* r13 = n*8 (row stride) */

	movsd	.Lfifth(%rip), %xmm15			/* 0.2 scalar */
	vbroadcastsd	.Lfifth(%rip), %ymm14	/* 0.2 x 4    */

/* ---------------- time-step loop ---------------- */
.Ltime_loop:
	movq	-48(%rbp), %r8
	testq	%r8, %r8
	jz	.Ldone
	decq	%r8
	movq	%r8, -48(%rbp)

	/* ======== pass 1: src = A, dst = B ======== */
	movq	-64(%rbp), %rdi		/* src = A */
	movq	-72(%rbp), %rsi		/* dst = B */

	movq	$1, %r8			/* i = 1 */
.Lrow1:
	cmpq	%r15, %r8
	jge	.Lrow1_done

	movq	%r8, %rax
	imulq	%r12, %rax		/* rax = i*n */
	leaq	(%rdi,%rax,8), %r9	/* src[i]   */
	leaq	(%rsi,%rax,8), %r10	/* dst[i]   */
	subq	%r12, %rax		/* rax = (i-1)*n */
	leaq	(%rdi,%rax,8), %r11	/* src[i-1] */
	addq	%r12, %rax
	addq	%r12, %rax		/* rax = (i+1)*n */
	leaq	(%rdi,%rax,8), %rbx	/* src[i+1] */

	movq	$1, %rax		/* j = 1 */
.Lcol1:
	movq	%r15, %rcx
	subq	%rax, %rcx		/* remaining = (n-2) - j + 1 */
	testq	%rcx, %rcx
	jz	.Lcol1_done
	cmpq	$4, %rcx
	jl	.Lcol1_scalar

	vmovupd	(%r9,%rax,8), %ymm0		/* src[i][j..j+3]   */
	vaddpd	-8(%r9,%rax,8), %ymm0, %ymm0	/* + src[i][j-1..]  */
	vaddpd	8(%r9,%rax,8), %ymm0, %ymm0	/* + src[i][j+1..]  */
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0	/* + src[i-1][j..]  */
	vaddpd	(%rbx,%rax,8), %ymm0, %ymm0	/* + src[i+1][j..]  */
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rax,8)
	addq	$4, %rax
	jmp	.Lcol1

.Lcol1_scalar:
	movsd	(%r9,%rax,8), %xmm0
	addsd	-8(%r9,%rax,8), %xmm0
	addsd	8(%r9,%rax,8), %xmm0
	addsd	(%r11,%rax,8), %xmm0
	addsd	(%rbx,%rax,8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	jmp	.Lcol1

.Lcol1_done:
	incq	%r8
	jmp	.Lrow1

.Lrow1_done:

	/* ======== pass 2: src = B, dst = A ======== */
	movq	-72(%rbp), %rdi		/* src = B */
	movq	-64(%rbp), %rsi		/* dst = A */

	movq	$1, %r8
.Lrow2:
	cmpq	%r15, %r8
	jge	.Lrow2_done

	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(%rdi,%rax,8), %r9
	leaq	(%rsi,%rax,8), %r10
	subq	%r12, %rax
	leaq	(%rdi,%rax,8), %r11
	addq	%r12, %rax
	addq	%r12, %rax
	leaq	(%rdi,%rax,8), %rbx

	movq	$1, %rax
.Lcol2:
	movq	%r15, %rcx
	subq	%rax, %rcx
	testq	%rcx, %rcx
	jz	.Lcol2_done
	cmpq	$4, %rcx
	jl	.Lcol2_scalar

	vmovupd	(%r9,%rax,8), %ymm0
	vaddpd	-8(%r9,%rax,8), %ymm0, %ymm0
	vaddpd	8(%r9,%rax,8), %ymm0, %ymm0
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0
	vaddpd	(%rbx,%rax,8), %ymm0, %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rax,8)
	addq	$4, %rax
	jmp	.Lcol2

.Lcol2_scalar:
	movsd	(%r9,%rax,8), %xmm0
	addsd	-8(%r9,%rax,8), %xmm0
	addsd	8(%r9,%rax,8), %xmm0
	addsd	(%r11,%rax,8), %xmm0
	addsd	(%rbx,%rax,8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	jmp	.Lcol2

.Lcol2_done:
	incq	%r8
	jmp	.Lrow2

.Lrow2_done:
	jmp	.Ltime_loop

.Ldone:
	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.Lfifth:
	.double	0.2
