/* call-id: 552708
 *
 * long cholesky(long n, double *A)
 *   in-place Cholesky factorization (lower triangle), row-major.
 *   returns 0 on success, or j+1 if the j-th pivot is not > 0.
 *
 * x86-64 System V, AT&T syntax.  Uses SSE2/AVX (no FMA, no AVX-512).
 */

	.text
	.globl	cholesky
	.type	cholesky, @function
	.p2align 4
cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		/* n            */
	movq	%rsi, %r15		/* A            */
	testq	%r14, %r14
	jle	.Lok

	leaq	0(,%r14,8), %rbx	/* stride = n*8 */
	xorq	%r8, %r8		/* j = 0        */
	movq	%r15, %r9		/* rowj = A     */

/* =====================================================================
 * column loop
 * ===================================================================== */
	.p2align 4
.Ljloop:
	/* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---------------------- */
	vmovsd	(%r9,%r8,8), %xmm15	/* d = A[j][j]  */
	movq	%r8, %rax		/* m = j        */
	xorq	%rdx, %rdx		/* byte offset  */
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	cmpq	$8, %rax
	jl	.Ldiag4

	.p2align 4
.Ldiag8:
	vmovupd	(%r9,%rdx), %ymm9
	vmovupd	32(%r9,%rdx), %ymm10
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	%ymm10, %ymm10, %ymm10
	vaddpd	%ymm9, %ymm4, %ymm4
	vaddpd	%ymm10, %ymm5, %ymm5
	addq	$64, %rdx
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Ldiag8

.Ldiag4:
	cmpq	$4, %rax
	jl	.Ldiagred
	vmovupd	(%r9,%rdx), %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4
	addq	$32, %rdx
	subq	$4, %rax

.Ldiagred:
	vaddpd	%ymm5, %ymm4, %ymm4
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	testq	%rax, %rax
	jz	.Ldiagdone

	.p2align 4
.Ldiagtl:
	vmovsd	(%r9,%rdx), %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	addq	$8, %rdx
	decq	%rax
	jnz	.Ldiagtl

.Ldiagdone:
	vsubsd	%xmm4, %xmm15, %xmm15	/* d -= sum */
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm15		/* d ? 0.0  */
	ja	.Lpos
	leaq	1(%r8), %rax		/* return j+1 */
	jmp	.Lepi

.Lpos:
	vsqrtsd	%xmm15, %xmm15, %xmm15
	vmovsd	%xmm15, (%r9,%r8,8)

	/* ---- rows i = j+1 .. n-1 ------------------------------------ */
	movq	%r14, %rcx
	subq	%r8, %rcx
	decq	%rcx			/* number of rows below */
	jle	.Lnextj
	leaq	(%r9,%rbx), %r10	/* p0 = row j+1 */

/* ---------- blocks of four rows ---------- */
	.p2align 4
.Lirow4:
	cmpq	$4, %rcx
	jl	.Lirow1
	leaq	(%r10,%rbx), %r11
	leaq	(%r11,%rbx), %r12
	leaq	(%r12,%rbx), %r13
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	movq	%r8, %rax
	xorq	%rdx, %rdx
	cmpq	$4, %rax
	jl	.L4red

	.p2align 4
.L4k:
	vmovupd	(%r9,%rdx), %ymm8
	vmovupd	(%r10,%rdx), %ymm9
	vmovupd	(%r11,%rdx), %ymm10
	vmovupd	(%r12,%rdx), %ymm11
	vmovupd	(%r13,%rdx), %ymm12
	vmulpd	%ymm8, %ymm9, %ymm9
	vmulpd	%ymm8, %ymm10, %ymm10
	vmulpd	%ymm8, %ymm11, %ymm11
	vmulpd	%ymm8, %ymm12, %ymm12
	vaddpd	%ymm9, %ymm4, %ymm4
	vaddpd	%ymm10, %ymm5, %ymm5
	vaddpd	%ymm11, %ymm6, %ymm6
	vaddpd	%ymm12, %ymm7, %ymm7
	addq	$32, %rdx
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.L4k

.L4red:
	vextractf128 $1, %ymm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4

	vextractf128 $1, %ymm5, %xmm9
	vaddpd	%xmm9, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm5

	vextractf128 $1, %ymm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm6

	vextractf128 $1, %ymm7, %xmm9
	vaddpd	%xmm9, %xmm7, %xmm7
	vunpckhpd %xmm7, %xmm7, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7

	testq	%rax, %rax
	jz	.L4fin

	.p2align 4
.L4tl:
	vmovsd	(%r9,%rdx), %xmm8
	vmovsd	(%r10,%rdx), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	vmovsd	(%r11,%rdx), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm5
	vmovsd	(%r12,%rdx), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm6
	vmovsd	(%r13,%rdx), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	addq	$8, %rdx
	decq	%rax
	jnz	.L4tl

.L4fin:
	vmovsd	(%r10,%r8,8), %xmm9
	vsubsd	%xmm4, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vmovsd	%xmm9, (%r10,%r8,8)

	vmovsd	(%r11,%r8,8), %xmm9
	vsubsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vmovsd	%xmm9, (%r11,%r8,8)

	vmovsd	(%r12,%r8,8), %xmm9
	vsubsd	%xmm6, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vmovsd	%xmm9, (%r12,%r8,8)

	vmovsd	(%r13,%r8,8), %xmm9
	vsubsd	%xmm7, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vmovsd	%xmm9, (%r13,%r8,8)

	leaq	(%r13,%rbx), %r10
	subq	$4, %rcx
	jmp	.Lirow4

/* ---------- leftover rows, one at a time ---------- */
	.p2align 4
.Lirow1:
	testq	%rcx, %rcx
	jle	.Lnextj

	.p2align 4
.Lirow1loop:
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	movq	%r8, %rax
	xorq	%rdx, %rdx
	cmpq	$8, %rax
	jl	.L1k4

	.p2align 4
.L1k8:
	vmovupd	(%r9,%rdx), %ymm8
	vmovupd	32(%r9,%rdx), %ymm10
	vmulpd	(%r10,%rdx), %ymm8, %ymm8
	vmulpd	32(%r10,%rdx), %ymm10, %ymm10
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm10, %ymm5, %ymm5
	addq	$64, %rdx
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.L1k8

.L1k4:
	cmpq	$4, %rax
	jl	.L1red
	vmovupd	(%r9,%rdx), %ymm8
	vmulpd	(%r10,%rdx), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	addq	$32, %rdx
	subq	$4, %rax

.L1red:
	vaddpd	%ymm5, %ymm4, %ymm4
	vextractf128 $1, %ymm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	testq	%rax, %rax
	jz	.L1fin

	.p2align 4
.L1tl:
	vmovsd	(%r9,%rdx), %xmm8
	vmulsd	(%r10,%rdx), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	addq	$8, %rdx
	decq	%rax
	jnz	.L1tl

.L1fin:
	vmovsd	(%r10,%r8,8), %xmm9
	vsubsd	%xmm4, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vmovsd	%xmm9, (%r10,%r8,8)
	addq	%rbx, %r10
	decq	%rcx
	jnz	.Lirow1loop

.Lnextj:
	addq	%rbx, %r9
	incq	%r8
	cmpq	%r14, %r8
	jl	.Ljloop

.Lok:
	xorl	%eax, %eax
.Lepi:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
