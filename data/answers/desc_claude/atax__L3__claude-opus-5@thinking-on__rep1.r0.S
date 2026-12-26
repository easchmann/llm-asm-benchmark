/* call-id: 937849 */
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   tmp = A * x        (m elements)
 *   y   = A^T * tmp    (n elements)
 *
 * Implemented as a single pass over A:
 *   for each row i:  d = dot(A[i][*], x);  y[*] += d * A[i][*]
 *
 * SysV AMD64:  rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

/* ---------------- y[0..n-1] = 0 ---------------- */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%rsi, %r13
	andq	$-4, %r13
.Lzero4:
	cmpq	%r13, %rax
	jge	.Lzero4e
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lzero4
.Lzero4e:
	cmpq	%rsi, %rax
	jge	.Lzeroe
	movq	$0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lzero4e
.Lzeroe:

/* ---------------- row loop ---------------- */
	movq	%rdx, %r11		/* current row pointer */
	movq	%rdi, %r12		/* rows remaining      */

.Lrow:
/* ---- phase 1: d = dot(row, x) ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax
	movq	%rsi, %r13
	andq	$-16, %r13
	cmpq	%r13, %rax
	jge	.Ldot16e
.Ldot16:
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	32(%r11,%rax,8), %ymm5
	vmovupd	64(%r11,%rax,8), %ymm6
	vmovupd	96(%r11,%rax,8), %ymm7
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rcx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rcx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rcx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%r13, %rax
	jl	.Ldot16
.Ldot16e:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	movq	%rsi, %r13
	andq	$-4, %r13
.Ldot4:
	cmpq	%r13, %rax
	jge	.Ldot4e
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot4
.Ldot4e:
	/* horizontal sum of ymm0 -> xmm0 (scalar) */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot1:
	cmpq	%rsi, %rax
	jge	.Ldot1e
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot1
.Ldot1e:
	/* keep the intermediate vector in tmp as well */
	vmovsd	%xmm0, (%r9)
	addq	$8, %r9

/* ---- phase 2: y += d * row ---- */
	vbroadcastsd %xmm0, %ymm15
	xorq	%rax, %rax
	movq	%rsi, %r13
	andq	$-16, %r13
	cmpq	%r13, %rax
	jge	.Lax16e
.Lax16:
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	32(%r11,%rax,8), %ymm5
	vmovupd	64(%r11,%rax,8), %ymm6
	vmovupd	96(%r11,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	32(%r8,%rax,8), %ymm5, %ymm5
	vaddpd	64(%r8,%rax,8), %ymm6, %ymm6
	vaddpd	96(%r8,%rax,8), %ymm7, %ymm7
	vmovupd	%ymm4, (%r8,%rax,8)
	vmovupd	%ymm5, 32(%r8,%rax,8)
	vmovupd	%ymm6, 64(%r8,%rax,8)
	vmovupd	%ymm7, 96(%r8,%rax,8)
	addq	$16, %rax
	cmpq	%r13, %rax
	jl	.Lax16
.Lax16e:
	movq	%rsi, %r13
	andq	$-4, %r13
.Lax4:
	cmpq	%r13, %rax
	jge	.Lax4e
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lax4
.Lax4e:
.Lax1:
	cmpq	%rsi, %rax
	jge	.Lax1e
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r8,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	incq	%rax
	jmp	.Lax1
.Lax1e:

	leaq	(%r11,%rsi,8), %r11	/* next row */
	decq	%r12
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
