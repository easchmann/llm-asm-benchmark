/* atax: y = A^T (A x)
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 * call-id: 897307
 */
	.text
	.globl	atax
	.type	atax, @function

atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	jle	.Lret
	testq	%rsi, %rsi
	jle	.Lret

/* ---------------- y[0..n-1] = 0 ---------------- */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%rsi, %r13
	subq	$4, %r13			/* n-4 */
.Lz4:
	cmpq	%r13, %rax
	jg	.Lz1
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lz4
.Lz1:
	cmpq	%rsi, %rax
	jge	.Lzdone
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lz1
.Lzdone:

/* ---------------- setup ---------------- */
	movq	%rsi, %r11
	shlq	$3, %r11			/* row stride in bytes = n*8 */
	movq	%rdx, %rbx			/* rbx = &A[i][0]           */
	xorq	%r12, %r12			/* i = 0                    */

/* ================ row loop ================ */
.Lrow:
/* ---- phase A: t = dot(A[i,:], x) ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax			/* j = 0 */

	movq	%rsi, %r13
	subq	$16, %r13			/* n-16 */
.Ld16:
	cmpq	%r13, %rax
	jg	.Ld4pre

	vmovupd	  (%rbx,%rax,8), %ymm4
	vmulpd	  (%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	32(%rbx,%rax,8), %ymm5
	vmulpd	32(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	64(%rbx,%rax,8), %ymm6
	vmulpd	64(%rcx,%rax,8), %ymm6, %ymm6
	vmovupd	96(%rbx,%rax,8), %ymm7
	vmulpd	96(%rcx,%rax,8), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	jmp	.Ld16

.Ld4pre:
	movq	%rsi, %r13
	subq	$4, %r13			/* n-4 */
.Ld4:
	cmpq	%r13, %rax
	jg	.Ldred
	vmovupd	(%rbx,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ld4

.Ldred:						/* horizontal reduction */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ld1:						/* scalar tail */
	cmpq	%rsi, %rax
	jge	.Ldend
	vmovsd	(%rbx,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ld1
.Ldend:
	vmovsd	%xmm0, (%r9,%r12,8)		/* tmp[i] = t */

/* ---- phase B: y += t * A[i,:] ---- */
	vbroadcastsd %xmm0, %ymm15		/* AVX2 reg-source broadcast */
	xorq	%rax, %rax

	movq	%rsi, %r13
	subq	$16, %r13
.Lb16:
	cmpq	%r13, %rax
	jg	.Lb4pre

	vmovupd	  (%rbx,%rax,8), %ymm4
	vmovupd	32(%rbx,%rax,8), %ymm5
	vmovupd	64(%rbx,%rax,8), %ymm6
	vmovupd	96(%rbx,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	  (%r8,%rax,8), %ymm4, %ymm4
	vaddpd	32(%r8,%rax,8), %ymm5, %ymm5
	vaddpd	64(%r8,%rax,8), %ymm6, %ymm6
	vaddpd	96(%r8,%rax,8), %ymm7, %ymm7
	vmovupd	%ymm4,   (%r8,%rax,8)
	vmovupd	%ymm5, 32(%r8,%rax,8)
	vmovupd	%ymm6, 64(%r8,%rax,8)
	vmovupd	%ymm7, 96(%r8,%rax,8)

	addq	$16, %rax
	jmp	.Lb16

.Lb4pre:
	movq	%rsi, %r13
	subq	$4, %r13
.Lb4:
	cmpq	%r13, %rax
	jg	.Lb1
	vmovupd	(%rbx,%rax,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lb4

.Lb1:
	cmpq	%rsi, %rax
	jge	.Lbend
	vmovsd	(%rbx,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	(%r8,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	incq	%rax
	jmp	.Lb1
.Lbend:

/* ---- next row ---- */
	addq	%r11, %rbx
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lrow

.Lret:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
