/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * s[j] = sum_i A[i*m+j] * r[i]        (s = A^T * r, m elements)
 * q[i] = sum_j A[i*m+j] * p[j]        (q = A   * p, n elements)
 *
 * A: n x m row-major.  s, p: m doubles; q, r: n doubles.
 * s and q are output-only; m, n >= 1 are runtime values; no aliasing.
 *
 * GNU assembler (AT&T), System V AMD64.  128-bit VEX (AVX/SSE2) only:
 * no AVX-512, no YMM registers.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* 6 pushes = 48 bytes; 7th argument (r) is now at 56(%rsp) */

	movq	%rdi, %rbx		/* rbx = m */
	movq	%rdx, %r12		/* r12 = A base */
	movq	%rcx, %r15		/* r15 = s base */
	movq	%r8,  %r14		/* r14 = q base */
	movq	%r9,  %r13		/* r13 = p base */
	movq	56(%rsp), %r11		/* r11 = r base */
	/* %rsi = n : outer row counter */

	movq	%rbx, %rbp
	shlq	$3, %rbp		/* rbp = m*8 = A row stride in bytes */

	movq	%rbx, %r8
	andq	$-2, %r8
	shlq	$3, %r8			/* r8 = vb = (m & ~1) * 8 : bytes of full double pairs */
	movq	%rbx, %r9
	andq	$1, %r9			/* r9 = tail element count (0 or 1) */

	/* ---- Zero s (m*8 bytes): 16-byte chunks, then 8-byte remainder --- */
	movq	%rbp, %rdx
	vxorpd	%xmm0, %xmm0, %xmm0
.Lzero:
	cmpq	$16, %rdx
	jb	.Lztail
	movq	%rbp, %rax
	subq	%rdx, %rax		/* rax = byte offset of next block */
	vmovupd	%xmm0, (%r15,%rax)
	subq	$16, %rdx
	jmp	.Lzero
.Lztail:
	testq	%rdx, %rdx
	jz	.Lzdone
	movq	%rbp, %rax
	subq	%rdx, %rax
	vmovsd	%xmm0, (%r15,%rax)
.Lzdone:

	/* ==== Outer loop: rows i = 0 .. n-1 ============================== */
.Louter:
	/* xmm2 = (r[i], r[i]) broadcast */
	vmovsd	(%r11), %xmm2
	vunpcklpd %xmm2, %xmm2, %xmm2
	xorl	%r10d, %r10d		/* r10 = intra-row byte offset */
	vxorpd	%xmm3, %xmm3, %xmm3	/* q accumulator (even pairs) */
	vxorpd	%xmm4, %xmm4, %xmm4	/* q accumulator (odd pairs)  */

	/* ---- Two double-pairs (4 doubles) per iteration ------------------ */
.Lpair:
	leaq	32(%r10), %rax
	cmpq	%r8, %rax
	ja	.Lleftover		/* need r10 + 32 <= vb */

	/* pair at r10 */
	vmovupd	(%r12,%r10), %xmm0	/* A[i][j..j+1] */
	vmovupd	(%r13,%r10), %xmm1	/* p[j..j+1] */
	vmulpd	%xmm0, %xmm1, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3	/* q partial */
	vmulpd	%xmm2, %xmm0, %xmm5	/* A * r_i */
	vmovupd	(%r15,%r10), %xmm6	/* s read-modify-write */
	vaddpd	%xmm5, %xmm6, %xmm6
	vmovupd	%xmm6, (%r15,%r10)

	/* pair at r10 + 16 */
	vmovupd	16(%r12,%r10), %xmm0
	vmovupd	16(%r13,%r10), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vmulpd	%xmm2, %xmm0, %xmm5
	vmovupd	16(%r15,%r10), %xmm6
	vaddpd	%xmm5, %xmm6, %xmm6
	vmovupd	%xmm6, 16(%r15,%r10)

	addq	$32, %r10
	jmp	.Lpair

	/* ---- One leftover double-pair (vb - r10 == 16 here) -------------- */
.Lleftover:
	cmpq	%r8, %r10
	jae	.Ltailprep
	vmovupd	(%r12,%r10), %xmm0
	vmovupd	(%r13,%r10), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vmulpd	%xmm2, %xmm0, %xmm5
	vmovupd	(%r15,%r10), %xmm6
	vaddpd	%xmm5, %xmm6, %xmm6
	vmovupd	%xmm6, (%r15,%r10)
	addq	$16, %r10

	/* ---- Scalar tail (at most one element) --------------------------- */
.Ltailprep:
	vxorpd	%xmm7, %xmm7, %xmm7	/* q tail accumulator, always zeroed */
	testq	%r9, %r9
	jz	.Lreduce
	movq	%r9, %rcx
.Ltail:
	vmovsd	(%r12,%r10), %xmm0	/* A[i][j] */
	vmovsd	(%r13,%r10), %xmm1	/* p[j] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* A*p      (xmm0 kept: still A) */
	vaddsd	%xmm1, %xmm7, %xmm7	/* q tail partial */
	vmulsd	%xmm0, %xmm2, %xmm5	/* A*r_i */
	vmovsd	(%r15,%r10), %xmm1	/* s[j] */
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%r10)	/* s[j] += A[i][j]*r[i] */
	addq	$8, %r10
	decq	%rcx
	jnz	.Ltail

	/* ---- Horizontal reduction of q, store q[i] ------------------------ */
.Lreduce:
	vaddpd	%xmm4, %xmm3, %xmm3	/* merge pair accumulators: (t0, t1) */
	vunpckhpd %xmm3, %xmm3, %xmm1	/* xmm1 = (t1, t1) */
	vaddsd	%xmm1, %xmm3, %xmm3	/* t0 + t1 */
	vaddsd	%xmm7, %xmm3, %xmm3	/* plus tail sum */
	vmovsd	%xmm3, (%r14)		/* q[i] */

	/* ---- Advance row --------------------------------------------------- */
	addq	%rbp, %r12		/* next A row */
	addq	$8, %r11		/* next r element */
	addq	$8, %r14		/* next q element */
	decq	%rsi
	jnz	.Louter

	/* ---- Epilogue ------------------------------------------------------- */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
.Lend_bicg:
	.size	bicg, .Lend_bicg - bicg
	.section	.note.GNU-stack,"",@progbits
