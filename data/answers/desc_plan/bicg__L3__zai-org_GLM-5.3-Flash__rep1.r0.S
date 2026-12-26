/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:  s[j] = sum_i A[i*m+j] * r[i]        (A^T * r)
 *            q[i] = sum_j A[i*m+j] * p[j]        (A * p)
 *
 * A is n x m row-major (A[i*m + j]); s, p have m elements; q, r have n
 * elements.  s and q are output-only (contents undefined on entry).
 * No arrays overlap, m >= 1, n >= 1 (all runtime values).
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (VEX) only: no AVX-512, no FMA3, no SSE3-only ops.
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
	/* 6 pushes = 48 bytes; 7th argument r is now at 56(%rsp) */

	movq	%rdi, %rbx		/* rbx = m */
	movq	%rdx, %r12		/* r12 = A base */
	movq	%rcx, %r15		/* r15 = s base */
	movq	%r8,  %r14		/* r14 = q base */
	movq	%r9,  %r13		/* r13 = p base */
	movq	56(%rsp), %r11		/* r11 = r base */
	/* %rsi = n, used as outer (row) loop counter -- unchanged */

	movq	%rbx, %rbp
	shlq	$3, %rbp		/* rbp = m*8 = A row stride in bytes */

	movq	%rbx, %r8
	andq	$-8, %r8
	shlq	$3, %r8			/* r8 = vb = (m & ~7) * 8 */
	movq	%rbx, %r9
	andq	$7, %r9			/* r9 = t = m & 7 (tail count) */

	/* ---- Zero s entirely (m*8 bytes) ------------------------------- */
	movq	%rbp, %rdx		/* rdx = bytes remaining */
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmpq	$32, %rdx
	jb	.Lzero_tail
	movq	%rbp, %rax
	subq	%rdx, %rax		/* rax = offset of next 32-byte block */
	vmovupd	%ymm0, (%r15,%rax)
	subq	$32, %rdx
	jmp	.Lzero_vec
.Lzero_tail:
	testq	%rdx, %rdx
	jz	.Lzero_done
	vxorpd	%xmm1, %xmm1, %xmm1
.Lzero_scalar:
	movq	%rbp, %rax
	subq	%rdx, %rax		/* rax = offset of next element */
	vmovsd	%xmm1, (%r15,%rax)
	subq	$8, %rdx
	jnz	.Lzero_scalar
.Lzero_done:

	/* ---- Outer loop over rows i = 0 .. n-1 ------------------------- */
.Louter:
	vbroadcastsd	(%r11), %ymm2	/* ymm2 = broadcast r[i]; low lane scalar */
	xorl	%r10d, %r10d		/* r10 = byte offset within row */
	vxorpd	%ymm3, %ymm3, %ymm3	/* q accumulator, even blocks */
	vxorpd	%ymm4, %ymm4, %ymm4	/* q accumulator, odd blocks */

	/* ---- Paired 8-double blocks ------------------------------------ */
.Lpair:
	leaq	128(%r10), %rax
	cmpq	%r8, %rax
	ja	.Lleftover		/* need r10 + 128 <= vb */

	/* even block (offset r10) */
	vmovupd	(%r12,%r10), %ymm0	/* A[i][j .. j+7] */
	vmovupd	(%r13,%r10), %ymm1	/* p[j .. j+7] */
	vmulpd	%ymm0, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3	/* q partial */
	vmulpd	%ymm0, %ymm2, %ymm5	/* A * r_i */
	vmovupd	(%r15,%r10), %ymm6	/* s read-modify-write */
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r15,%r10)

	/* odd block (offset r10 + 64) */
	vmovupd	64(%r12,%r10), %ymm0
	vmovupd	64(%r13,%r10), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm0, %ymm2, %ymm5
	vmovupd	64(%r15,%r10), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%r15,%r10)

	addq	$128, %r10
	jmp	.Lpair

	/* ---- Single leftover block (only when floor(m/8) is odd) ------- */
.Lleftover:
	cmpq	%r8, %r10
	jae	.Ltail_prep
	vmovupd	(%r12,%r10), %ymm0
	vmovupd	(%r13,%r10), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3	/* leftover block index is even */
	vmulpd	%ymm0, %ymm2, %ymm5
	vmovupd	(%r15,%r10), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r15,%r10)
	addq	$64, %r10

	/* ---- Scalar tail loop (t = m % 8 elements) --------------------- */
.Ltail_prep:
	vxorpd	%xmm7, %xmm7, %xmm7	/* q tail accumulator (always zeroed) */
	movq	%r9, %rcx
	testq	%rcx, %rcx
	jz	.Lreduce
.Ltail:
	vmovsd	(%r12,%r10), %xmm0	/* A[i][j] */
	vmovsd	(%r13,%r10), %xmm1	/* p[j] */
	vmulpd	%xmm0, %xmm1, %xmm0	/* vmulsd semantics */
	vaddsd	%xmm0, %xmm7, %xmm7	/* q tail partial */
	vmulpd	%xmm0, %xmm2, %xmm0	/* A[i][j] * r_i */
	vmovsd	(%r15,%r10), %xmm1	/* s[j] (zero-initialized) */
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%r10)	/* s[j] += ... */
	addq	$8, %r10
	decq	%rcx
	jnz	.Ltail

	/* ---- Horizontal reduction of q, store q[i] --------------------- */
.Lreduce:
	vaddpd	%ymm4, %ymm3, %ymm3
	vextractf128	$1, %ymm3, %xmm0
	vaddpd	%xmm3, %xmm0, %xmm0	/* lane0 = b0+b2, lane1 = b1+b3 */
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* full sum of 4 lanes */
	vaddsd	%xmm7, %xmm0, %xmm0	/* add tail sum */
	vmovsd	%xmm0, (%r14)		/* q[i] = result */

	/* ---- Advance to next row --------------------------------------- */
	addq	%rbp, %r12		/* next A row */
	addq	$8, %r11		/* next r element */
	addq	$8, %r14		/* next q element */
	decq	%rsi
	jnz	.Louter

	/* ---- Epilogue --------------------------------------------------- */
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
