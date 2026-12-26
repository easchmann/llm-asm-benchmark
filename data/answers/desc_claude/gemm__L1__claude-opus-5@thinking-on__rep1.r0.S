/* gemm: C = beta*C + alpha*A*B
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ymm15 = beta broadcast, xmm0 keeps alpha */
	vbroadcastsd %xmm1, %ymm15

	movq	%rdi, %r10		/* i counter = ni            */
	movq	%rsi, %r12
	shlq	$3, %r12		/* r12 = nj*8 (row stride of C and B) */
	movq	%rdx, %rdi
	shlq	$3, %rdi		/* rdi = nk*8 (row stride of A)       */

/* ------------------------------------------------------------------ */
/* loop over rows i                                                    */
/* ------------------------------------------------------------------ */
.Lrow:
	/* ---- C[i][*] *= beta ---- */
	movq	%rcx, %rax		/* running C pointer */
	movq	%rsi, %rbx		/* remaining columns */

.Lbeta16:
	cmpq	$16, %rbx
	jl	.Lbeta4
	vmovupd	(%rax), %ymm2
	vmovupd	32(%rax), %ymm3
	vmovupd	64(%rax), %ymm4
	vmovupd	96(%rax), %ymm5
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmovupd	%ymm2, (%rax)
	vmovupd	%ymm3, 32(%rax)
	vmovupd	%ymm4, 64(%rax)
	vmovupd	%ymm5, 96(%rax)
	addq	$128, %rax
	subq	$16, %rbx
	jmp	.Lbeta16

.Lbeta4:
	cmpq	$4, %rbx
	jl	.Lbeta1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	subq	$4, %rbx
	jmp	.Lbeta4

.Lbeta1:
	testq	%rbx, %rbx
	jz	.Lbeta_done
.Lbeta1l:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	decq	%rbx
	jnz	.Lbeta1l
.Lbeta_done:

	/* ---- loop over k ---- */
	movq	%rdx, %r11		/* k counter = nk        */
	movq	%r8,  %r13		/* &A[i][0]              */
	movq	%r9,  %r14		/* &B[0][0]              */
	testq	%r11, %r11
	jle	.Lk_done

.Lk:
	/* ymm1 = alpha * A[i][k] broadcast */
	vmovsd	(%r13), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vbroadcastsd %xmm1, %ymm1

	movq	%rcx, %rax		/* C row pointer */
	movq	%r14, %r15		/* B row pointer */
	movq	%rsi, %rbx		/* remaining columns */

.Lj16:
	cmpq	$16, %rbx
	jl	.Lj4
	vmovupd	(%r15), %ymm2
	vmovupd	32(%r15), %ymm3
	vmovupd	64(%r15), %ymm4
	vmovupd	96(%r15), %ymm5
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	(%rax), %ymm2, %ymm2
	vaddpd	32(%rax), %ymm3, %ymm3
	vaddpd	64(%rax), %ymm4, %ymm4
	vaddpd	96(%rax), %ymm5, %ymm5
	vmovupd	%ymm2, (%rax)
	vmovupd	%ymm3, 32(%rax)
	vmovupd	%ymm4, 64(%rax)
	vmovupd	%ymm5, 96(%rax)
	addq	$128, %rax
	addq	$128, %r15
	subq	$16, %rbx
	jmp	.Lj16

.Lj4:
	cmpq	$4, %rbx
	jl	.Lj1
	vmovupd	(%r15), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	addq	$32, %r15
	subq	$4, %rbx
	jmp	.Lj4

.Lj1:
	testq	%rbx, %rbx
	jz	.Lj_done
.Lj1l:
	vmovsd	(%r15), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	addq	$8, %r15
	decq	%rbx
	jnz	.Lj1l
.Lj_done:

	addq	$8, %r13		/* next A element in row i */
	addq	%r12, %r14		/* next B row              */
	decq	%r11
	jnz	.Lk
.Lk_done:

	addq	%r12, %rcx		/* next C row */
	addq	%rdi, %r8		/* next A row */
	decq	%r10
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
