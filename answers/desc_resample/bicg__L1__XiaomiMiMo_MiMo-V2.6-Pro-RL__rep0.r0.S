/*
 *  void bicg(long m, long n, const double *A, double *s,
 *            double *q, const double *p, const double *r);
 *
 *  A is n x m, row major: A[i][j] == A[i*m + j]
 *  s, p : length m        q, r : length n
 */
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	/* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r */

	/* ------------------------------------------------------------------
	 * 1)  s[0..m) <- 0
	 * ---------------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0
	mov	%rcx, %rax			/* rax = &s[0]            */
	mov	%rdi, %r10
	shr	$2, %r10			/* r10 = m / 4            */
	jz	.Lzs_tail
	.p2align 4
.Lzs_vec:
	vmovupd	%ymm0, (%rax)
	add	$32, %rax
	dec	%r10
	jnz	.Lzs_vec
.Lzs_tail:
	mov	%rdi, %r10
	and	$3, %r10			/* r10 = m % 4            */
	jz	.Lrows
.Lzs_sc:
	vmovsd	%xmm0, (%rax)
	add	$8, %rax
	dec	%r10
	jnz	.Lzs_sc

	/* ------------------------------------------------------------------
	 * 2)  per row:  q[i] = sum_j A[i][j]*p[j]  and  s[j] += r[i]*A[i][j]
	 * ---------------------------------------------------------------- */
.Lrows:
	mov	8(%rsp), %r11			/* r11 = &r[0]            */

.Lrow:
	vbroadcastsd (%r11), %ymm8		/* ymm8 = r[i] (broadcast) */

	vpxor	%ymm0, %ymm0, %ymm0		/* dot accumulators       */
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

	xor	%r10, %r10			/* j = 0                  */
	mov	%rdi, %rax
	shr	$4, %rax			/* rax = m / 16           */
	jz	.Lrest

	.p2align 4
.Lv16:
	/* 16 columns at a time (4 vectors) */
	vmovupd	(%rdx,%r10,8),   %ymm4
	vmovupd	32(%rdx,%r10,8), %ymm5
	vmovupd	64(%rdx,%r10,8), %ymm6
	vmovupd	96(%rdx,%r10,8), %ymm7

	vmovupd	(%r9,%r10,8),    %ymm9
	vmulpd	%ymm4, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0

	vmovupd	32(%r9,%r10,8),  %ymm10
	vmulpd	%ymm5, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1

	vmovupd	64(%r9,%r10,8),  %ymm11
	vmulpd	%ymm6, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2

	vmovupd	96(%r9,%r10,8),  %ymm12
	vmulpd	%ymm7, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3

	vmulpd	%ymm4, %ymm8, %ymm13
	vmovupd	(%rcx,%r10,8),   %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmovupd	%ymm14, (%rcx,%r10,8)

	vmulpd	%ymm5, %ymm8, %ymm13
	vmovupd	32(%rcx,%r10,8), %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmovupd	%ymm14, 32(%rcx,%r10,8)

	vmulpd	%ymm6, %ymm8, %ymm13
	vmovupd	64(%rcx,%r10,8), %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmovupd	%ymm14, 64(%rcx,%r10,8)

	vmulpd	%ymm7, %ymm8, %ymm13
	vmovupd	96(%rcx,%r10,8), %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmovupd	%ymm14, 96(%rcx,%r10,8)

	add	$16, %r10
	dec	%rax
	jnz	.Lv16

	/* ---------------- leftovers: up to 15 columns ---------------- */
.Lrest:
	mov	%rdi, %rax
	and	$15, %rax			/* rax = m % 16           */
	cmp	$4, %rax
	jb	.Lsc_prep

	.p2align 4
.Lv4:
	vmovupd	(%rdx,%r10,8), %ymm4
	vmovupd	(%r9,%r10,8),  %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmulpd	%ymm4, %ymm8, %ymm6
	vmovupd	(%rcx,%r10,8), %ymm7
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%rcx,%r10,8)

	add	$4, %r10
	sub	$4, %rax
	cmp	$4, %rax
	jae	.Lv4

	/* ---------------- scalar tail: up to 3 columns --------------- */
.Lsc_prep:
	test	%rax, %rax
	jz	.Lsum
.Lsc:
	vmovsd	(%rdx,%r10,8), %xmm4
	vmovsd	(%r9,%r10,8),  %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	vmulsd	%xmm4, %xmm8, %xmm6
	vmovsd	(%rcx,%r10,8), %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, (%rcx,%r10,8)

	add	$1, %r10
	dec	%rax
	jnz	.Lsc

	/* ---------------- horizontal sum -> q[i] --------------------- */
.Lsum:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	add	$8, %r8				/* next q[i]              */
	add	$8, %r11			/* next r[i]              */
	dec	%rsi
	jnz	.Lrow

	vzeroupper
	ret

	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
