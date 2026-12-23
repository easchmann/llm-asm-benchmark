/* gemm: C = beta*C + alpha*A*B   (row-major)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 *
 * Register usage inside:
 *   r11 = nj*8            (row stride of B and C, in bytes)
 *   r12 = (nj*8) & -128   (limit for 16-wide j blocks)
 *   rsi = (nj*8) & -32    (limit for  4-wide j blocks)
 *   r13 = nk*8            (row stride of A, in bytes)
 *   rdi = remaining rows
 *   rcx = pointer to current C row,  r14 = next C row
 *   r8  = pointer to current A row,  r15 = next A row
 *   rax = j offset (bytes), r10 = k offset (bytes), rbx = current B row
 *   ymm14 = alpha broadcast, ymm15 = beta broadcast
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm14		/* alpha */
	vbroadcastsd	%xmm1, %ymm15		/* beta  */

	movq	%rsi, %r11
	shlq	$3, %r11			/* njb = nj*8 */
	movq	%r11, %r12
	andq	$-128, %r12			/* 16-double block limit */
	movq	%r11, %rsi
	andq	$-32, %rsi			/*  4-double block limit */
	movq	%rdx, %r13
	shlq	$3, %r13			/* nkb = nk*8 */

/* ======================= two rows at a time ======================= */
.Lrow2:
	cmpq	$2, %rdi
	jl	.Lrow1_entry

	leaq	(%rcx,%r11), %r14		/* C row i+1 */
	leaq	(%r8,%r13), %r15		/* A row i+1 */

	xorq	%rax, %rax

	/* ---------------- 16 doubles per j block ---------------- */
	cmpq	%r12, %rax
	jge	.L2_w4chk
.L2_w16:
	vmulpd	(%rcx,%rax), %ymm15, %ymm0
	vmulpd	32(%rcx,%rax), %ymm15, %ymm1
	vmulpd	64(%rcx,%rax), %ymm15, %ymm2
	vmulpd	96(%rcx,%rax), %ymm15, %ymm3
	vmulpd	(%r14,%rax), %ymm15, %ymm4
	vmulpd	32(%r14,%rax), %ymm15, %ymm5
	vmulpd	64(%r14,%rax), %ymm15, %ymm6
	vmulpd	96(%r14,%rax), %ymm15, %ymm7

	movq	%r9, %rbx
	xorq	%r10, %r10
.L2_w16_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vbroadcastsd	%xmm12, %ymm12
	vmulsd	(%r15,%r10), %xmm14, %xmm13
	vbroadcastsd	%xmm13, %ymm13

	vmovupd	(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm13, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4

	vmovupd	32(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm8, %ymm13, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5

	vmovupd	64(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm13, %ymm9
	vaddpd	%ymm9, %ymm6, %ymm6

	vmovupd	96(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	vmulpd	%ymm8, %ymm13, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7

	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L2_w16_k

	vmovupd	%ymm0, (%rcx,%rax)
	vmovupd	%ymm1, 32(%rcx,%rax)
	vmovupd	%ymm2, 64(%rcx,%rax)
	vmovupd	%ymm3, 96(%rcx,%rax)
	vmovupd	%ymm4, (%r14,%rax)
	vmovupd	%ymm5, 32(%r14,%rax)
	vmovupd	%ymm6, 64(%r14,%rax)
	vmovupd	%ymm7, 96(%r14,%rax)

	addq	$128, %rax
	cmpq	%r12, %rax
	jl	.L2_w16

	/* ---------------- 4 doubles per j block ---------------- */
.L2_w4chk:
	cmpq	%rsi, %rax
	jge	.L2_s1chk
.L2_w4:
	vmulpd	(%rcx,%rax), %ymm15, %ymm0
	vmulpd	(%r14,%rax), %ymm15, %ymm4
	movq	%r9, %rbx
	xorq	%r10, %r10
.L2_w4_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vbroadcastsd	%xmm12, %ymm12
	vmulsd	(%r15,%r10), %xmm14, %xmm13
	vbroadcastsd	%xmm13, %ymm13
	vmovupd	(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm13, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4
	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L2_w4_k
	vmovupd	%ymm0, (%rcx,%rax)
	vmovupd	%ymm4, (%r14,%rax)
	addq	$32, %rax
	cmpq	%rsi, %rax
	jl	.L2_w4

	/* ---------------- scalar tail ---------------- */
.L2_s1chk:
	cmpq	%r11, %rax
	jge	.L2_done
.L2_s1:
	vmulsd	(%rcx,%rax), %xmm15, %xmm0
	vmulsd	(%r14,%rax), %xmm15, %xmm4
	movq	%r9, %rbx
	xorq	%r10, %r10
.L2_s1_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vmulsd	(%r15,%r10), %xmm14, %xmm13
	vmovsd	(%rbx,%rax), %xmm8
	vmulsd	%xmm8, %xmm12, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm8, %xmm13, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L2_s1_k
	vmovsd	%xmm0, (%rcx,%rax)
	vmovsd	%xmm4, (%r14,%rax)
	addq	$8, %rax
	cmpq	%r11, %rax
	jl	.L2_s1

.L2_done:
	leaq	(%rcx,%r11,2), %rcx
	leaq	(%r8,%r13,2), %r8
	subq	$2, %rdi
	jmp	.Lrow2

/* ======================= remaining single row ======================= */
.Lrow1_entry:
	testq	%rdi, %rdi
	jle	.Ldone

	xorq	%rax, %rax

	/* ---------------- 16 doubles per j block ---------------- */
	cmpq	%r12, %rax
	jge	.L1_w4chk
.L1_w16:
	vmulpd	(%rcx,%rax), %ymm15, %ymm0
	vmulpd	32(%rcx,%rax), %ymm15, %ymm1
	vmulpd	64(%rcx,%rax), %ymm15, %ymm2
	vmulpd	96(%rcx,%rax), %ymm15, %ymm3

	movq	%r9, %rbx
	xorq	%r10, %r10
.L1_w16_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vbroadcastsd	%xmm12, %ymm12

	vmovupd	(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmovupd	32(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmovupd	64(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmovupd	96(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3

	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L1_w16_k

	vmovupd	%ymm0, (%rcx,%rax)
	vmovupd	%ymm1, 32(%rcx,%rax)
	vmovupd	%ymm2, 64(%rcx,%rax)
	vmovupd	%ymm3, 96(%rcx,%rax)

	addq	$128, %rax
	cmpq	%r12, %rax
	jl	.L1_w16

	/* ---------------- 4 doubles per j block ---------------- */
.L1_w4chk:
	cmpq	%rsi, %rax
	jge	.L1_s1chk
.L1_w4:
	vmulpd	(%rcx,%rax), %ymm15, %ymm0
	movq	%r9, %rbx
	xorq	%r10, %r10
.L1_w4_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vbroadcastsd	%xmm12, %ymm12
	vmovupd	(%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm12, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L1_w4_k
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	cmpq	%rsi, %rax
	jl	.L1_w4

	/* ---------------- scalar tail ---------------- */
.L1_s1chk:
	cmpq	%r11, %rax
	jge	.Ldone
.L1_s1:
	vmulsd	(%rcx,%rax), %xmm15, %xmm0
	movq	%r9, %rbx
	xorq	%r10, %r10
.L1_s1_k:
	vmulsd	(%r8,%r10), %xmm14, %xmm12
	vmovsd	(%rbx,%rax), %xmm8
	vmulsd	%xmm8, %xmm12, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	addq	%r11, %rbx
	addq	$8, %r10
	cmpq	%r13, %r10
	jl	.L1_s1_k
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	%r11, %rax
	jl	.L1_s1

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
