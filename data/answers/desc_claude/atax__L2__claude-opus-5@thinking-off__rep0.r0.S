	.text
	.globl	atax
	.type	atax, @function

/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */
atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

	movq	%rdi, %r10		/* m */
	movq	%rsi, %r11		/* n */
	movq	%rdx, %r12		/* A base */
	movq	%rcx, %r13		/* x */
	movq	%r8,  %r14		/* y */
	movq	%r9,  %r15		/* tmp */

	movq	%r11, %rbx
	shlq	$3, %rbx		/* row stride in bytes = n*8 */

/* ---------------- Phase 1: tmp = A * x ---------------- */
	xorq	%rbp, %rbp		/* i = 0 */
	movq	%r12, %rdx		/* row pointer */

.Lp1_row:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3

	xorq	%rax, %rax		/* j = 0 */
	movq	%r11, %rcx
	subq	$16, %rcx		/* limit for 16-wide */
	js	.Lp1_tail8

.Lp1_16:
	vmovupd	(%rdx,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmovupd	64(%rdx,%rax,8), %ymm6
	vmovupd	96(%rdx,%rax,8), %ymm7
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vmulpd	32(%r13,%rax,8), %ymm5, %ymm5
	vmulpd	64(%r13,%rax,8), %ymm6, %ymm6
	vmulpd	96(%r13,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%rcx, %rax
	jle	.Lp1_16

.Lp1_tail8:
	movq	%r11, %rcx
	subq	$8, %rcx
	cmpq	%rcx, %rax
	jg	.Lp1_tail4
	vmovupd	(%rdx,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vmulpd	32(%r13,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$8, %rax

.Lp1_tail4:
	movq	%r11, %rcx
	subq	$4, %rcx
	cmpq	%rcx, %rax
	jg	.Lp1_reduce
	vmovupd	(%rdx,%rax,8), %ymm4
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax

.Lp1_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* scalar remainder */
	cmpq	%r11, %rax
	jge	.Lp1_store
.Lp1_scalar:
	vmovsd	(%rdx,%rax,8), %xmm4
	vmulsd	(%r13,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	cmpq	%r11, %rax
	jl	.Lp1_scalar

.Lp1_store:
	vmovsd	%xmm0, (%r15,%rbp,8)
	addq	%rbx, %rdx
	incq	%rbp
	cmpq	%r10, %rbp
	jl	.Lp1_row

/* ---------------- Phase 2: y = A^T * tmp ---------------- */
	/* zero y */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	movq	%r11, %rcx
	subq	$4, %rcx
	js	.Lz_scalar
.Lz_vec:
	vmovupd	%ymm0, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jle	.Lz_vec
.Lz_scalar:
	cmpq	%r11, %rax
	jge	.Lp2_init
.Lz_s:
	vmovsd	%xmm0, (%r14,%rax,8)
	incq	%rax
	cmpq	%r11, %rax
	jl	.Lz_s

.Lp2_init:
	xorq	%rbp, %rbp		/* i = 0 */
	movq	%r12, %rdx		/* row pointer */

.Lp2_row:
	vbroadcastsd (%r15,%rbp,8), %ymm15

	xorq	%rax, %rax
	movq	%r11, %rcx
	subq	$16, %rcx
	js	.Lp2_tail8

.Lp2_16:
	vmovupd	(%rdx,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmovupd	64(%rdx,%rax,8), %ymm6
	vmovupd	96(%rdx,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vaddpd	32(%r14,%rax,8), %ymm5, %ymm5
	vaddpd	64(%r14,%rax,8), %ymm6, %ymm6
	vaddpd	96(%r14,%rax,8), %ymm7, %ymm7
	vmovupd	%ymm4, (%r14,%rax,8)
	vmovupd	%ymm5, 32(%r14,%rax,8)
	vmovupd	%ymm6, 64(%r14,%rax,8)
	vmovupd	%ymm7, 96(%r14,%rax,8)
	addq	$16, %rax
	cmpq	%rcx, %rax
	jle	.Lp2_16

.Lp2_tail8:
	movq	%r11, %rcx
	subq	$8, %rcx
	cmpq	%rcx, %rax
	jg	.Lp2_tail4
	vmovupd	(%rdx,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vaddpd	32(%r14,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm4, (%r14,%rax,8)
	vmovupd	%ymm5, 32(%r14,%rax,8)
	addq	$8, %rax

.Lp2_tail4:
	movq	%r11, %rcx
	subq	$4, %rcx
	cmpq	%rcx, %rax
	jg	.Lp2_scalar
	vmovupd	(%rdx,%rax,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax

.Lp2_scalar:
	cmpq	%r11, %rax
	jge	.Lp2_next
.Lp2_s:
	vmovsd	(%rdx,%rax,8), %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%r11, %rax
	jl	.Lp2_s

.Lp2_next:
	addq	%rbx, %rdx
	incq	%rbp
	cmpq	%r10, %rbp
	jl	.Lp2_row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
