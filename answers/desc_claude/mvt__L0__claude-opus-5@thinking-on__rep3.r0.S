/* mvt: x1[i] += sum_j A[i*n+j]*y_1[j] ; x2[i] += sum_j A[j*n+i]*y_2[j]
 *
 * System V AMD64:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Uses AVX (no FMA, so rounding matches the plain C multiply-then-add).
 * call-id: 648766
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %r10
	shlq	$3, %r10		/* row stride in bytes = n*8 */

/* ---------------------------------------------------------------- */
/* Loop 1:  row-wise dot products                                   */
/*   for i: x1[i] += dot(A + i*n, y_1, n)                           */
/* ---------------------------------------------------------------- */
	xorq	%r11, %r11		/* i = 0 */
	movq	%r9, %rax		/* row pointer = A */

.L1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorq	%rbx, %rbx		/* j = 0 */
	movq	%rdi, %r12
	subq	$16, %r12		/* n - 16 */

.L1_j16:
	cmpq	%r12, %rbx
	jg	.L1_j4_pre
	vmovupd	(%rcx,%rbx,8), %ymm4
	vmovupd	32(%rcx,%rbx,8), %ymm5
	vmovupd	64(%rcx,%rbx,8), %ymm6
	vmovupd	96(%rcx,%rbx,8), %ymm7
	vmulpd	(%rax,%rbx,8), %ymm4, %ymm4
	vmulpd	32(%rax,%rbx,8), %ymm5, %ymm5
	vmulpd	64(%rax,%rbx,8), %ymm6, %ymm6
	vmulpd	96(%rax,%rbx,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rbx
	jmp	.L1_j16

.L1_j4_pre:
	movq	%rdi, %r12
	subq	$4, %r12		/* n - 4 */
.L1_j4:
	cmpq	%r12, %rbx
	jg	.L1_hsum
	vmovupd	(%rcx,%rbx,8), %ymm4
	vmulpd	(%rax,%rbx,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rbx
	jmp	.L1_j4

.L1_hsum:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.L1_scal:
	cmpq	%rdi, %rbx
	jge	.L1_store
	vmovsd	(%rcx,%rbx,8), %xmm1
	vmulsd	(%rax,%rbx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rbx
	jmp	.L1_scal

.L1_store:
	vaddsd	(%rsi,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r11,8)
	addq	%r10, %rax		/* next row */
	incq	%r11
	cmpq	%rdi, %r11
	jl	.L1_row

/* ---------------------------------------------------------------- */
/* Loop 2:  column-wise, vectorized across i (unit stride)          */
/*   blocks of 16 i's: acc = x2[i..i+15]; for j: acc += A[j][i..]*y2 */
/* ---------------------------------------------------------------- */
	xorq	%r11, %r11		/* i = 0 */
	movq	%rdi, %r12
	subq	$16, %r12		/* n - 16 */

.L2_i16:
	cmpq	%r12, %r11
	jg	.L2_i4_pre
	leaq	(%rdx,%r11,8), %rbx	/* &x2[i] */
	vmovupd	(%rbx), %ymm0
	vmovupd	32(%rbx), %ymm1
	vmovupd	64(%rbx), %ymm2
	vmovupd	96(%rbx), %ymm3
	leaq	(%r9,%r11,8), %r13	/* &A[0*n + i] */
	xorq	%r14, %r14		/* j = 0 */
.L2_i16_j:
	vbroadcastsd (%r8,%r14,8), %ymm4
	vmulpd	(%r13), %ymm4, %ymm5
	vmulpd	32(%r13), %ymm4, %ymm6
	vmulpd	64(%r13), %ymm4, %ymm7
	vmulpd	96(%r13), %ymm4, %ymm4
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	%r10, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.L2_i16_j
	vmovupd	%ymm0, (%rbx)
	vmovupd	%ymm1, 32(%rbx)
	vmovupd	%ymm2, 64(%rbx)
	vmovupd	%ymm3, 96(%rbx)
	addq	$16, %r11
	jmp	.L2_i16

.L2_i4_pre:
	movq	%rdi, %r12
	subq	$4, %r12		/* n - 4 */
.L2_i4:
	cmpq	%r12, %r11
	jg	.L2_i1
	leaq	(%rdx,%r11,8), %rbx
	vmovupd	(%rbx), %ymm0
	leaq	(%r9,%r11,8), %r13
	xorq	%r14, %r14
.L2_i4_j:
	vbroadcastsd (%r8,%r14,8), %ymm4
	vmulpd	(%r13), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	%r10, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.L2_i4_j
	vmovupd	%ymm0, (%rbx)
	addq	$4, %r11
	jmp	.L2_i4

.L2_i1:
	cmpq	%rdi, %r11
	jge	.Lret
	vmovsd	(%rdx,%r11,8), %xmm0
	leaq	(%r9,%r11,8), %r13
	xorq	%r14, %r14
.L2_i1_j:
	vmovsd	(%r8,%r14,8), %xmm1
	vmulsd	(%r13), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r10, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.L2_i1_j
	vmovsd	%xmm0, (%rdx,%r11,8)
	incq	%r11
	jmp	.L2_i1

.Lret:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
