/*
 * atax(long m, long n, const double *A, const double *x,
 *      double *y, double *tmp)
 *
 * Computes tmp = A*x (one row at a time) and y = A^T * tmp.
 *   for j: y[j] = 0
 *   for i in 0..m-1:
 *       tmp[i] = dot(A[i][:], x)
 *       y += A[i][:] * tmp[i]
 *
 * System V AMD64 calling convention:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * AVX (256-bit packed double) implementation. No FMA, no AVX-512.
 * All vector memory accesses are unaligned-safe (vmovupd / memory
 * operands on arithmetic ops). All j-loops are top-tested so
 * zero-trip remainder loops are safe; the outer loop is a do-while,
 * valid because m >= 1.
 *
 * Register map:
 *   rbx  = row cursor        Ar = A + 8*i*n    (steps by r10 per row)
 *   r12  = tmp cursor        Tp = tmp + i      (steps by 8 per row)
 *   r13  = end of A          Ae = A + 8*m*n    (outer loop bound)
 *   r14  = NB8 = (8*n) & -64 (8-wide dot loop byte bound)
 *   r15  = NB4 = (8*n) & -32 (4-wide loop byte bound)
 *   r10  = NB  = 8*n         (row stride / scalar-tail byte bound)
 *   rax  = j8 = 8*j          (offset within row / x / y)
 *   ymm0,ymm1 = dot accumulators; ymm2 = scratch; ymm4 = broadcast tmp[i]
 *   xmm0-xmm4 = VEX scalar forms for reduction and scalar tails
 */

	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Loop-invariant bounds and cursors. */
	leaq	(,%rsi,8), %r10		/* r10 = NB = 8*n              */
	movq	%r10, %r14
	andq	$-64, %r14		/* r14 = NB & -64 (8 doubles)  */
	movq	%r10, %r15
	andq	$-32, %r15		/* r15 = NB & -32 (4 doubles)  */
	movq	%rdi, %rax
	imulq	%rsi, %rax		/* rax = m*n                   */
	leaq	(%rdx,%rax,8), %r13	/* r13 = Ae = A + 8*m*n        */
	movq	%rdx, %rbx		/* rbx = Ar = A                */
	movq	%r9, %r12		/* r12 = Tp = tmp              */

	/* ---------- Phase A: y[0..n-1] = 0.0 ---------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j8 = 0                      */
.Lzero_v:
	cmpq	%r15, %rax		/* while (j8 < NB4)            */
	jae	.Lzero_s
	vmovupd	%ymm0, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lzero_v
.Lzero_s:
	cmpq	%r10, %rax		/* while (j8 < NB)             */
	jae	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lzero_s
.Lzero_done:

	/* ---------- Phase B: one row per iteration ---------- */
.Lrow:
	/* ----- Inner 1: tmp[i] = dot(A[i][:], x) ----- */
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 = 0                    */
	vxorpd	%ymm1, %ymm1, %ymm1	/* acc1 = 0                    */
	xorl	%eax, %eax		/* j8 = 0                      */
.Ldot8:
	cmpq	%r14, %rax		/* while (j8 < NB8)            */
	jae	.Ldot4
	vmovupd	(%rbx,%rax), %ymm2
	vmulpd	(%rcx,%rax), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* acc0 += A[j..j+3]*x[j..j+3] */
	vmovupd	32(%rbx,%rax), %ymm2
	vmulpd	32(%rcx,%rax), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1	/* acc1 += A[j+4..]*x[j+4..]   */
	addq	$64, %rax
	jmp	.Ldot8
.Ldot4:
	cmpq	%r15, %rax		/* while (j8 < NB4)            */
	jae	.Lreduce
	vmovupd	(%rbx,%rax), %ymm2
	vmulpd	(%rcx,%rax), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Ldot4
.Lreduce:
	/* Fold ymm0,ymm1 (4+4 partial sums) into xmm0 scalar. */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_s:
	cmpq	%r10, %rax		/* scalar tail: while (j8 < NB) */
	jae	.Lstore_tmp
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	(%rcx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ldot_s
.Lstore_tmp:
	vmovsd	%xmm0, (%r12)		/* tmp[i] = result             */

	/* ----- Inner 2: y[j] += A[i][j] * tmp[i] ----- */
	vbroadcastsd (%r12), %ymm4	/* ymm4 = tmp[i] in all lanes  */
	xorl	%eax, %eax		/* j8 = 0                      */
.Lupd_v:
	cmpq	%r15, %rax		/* while (j8 < NB4)            */
	jae	.Lupd_s
	vmovupd	(%rbx,%rax), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	(%r8,%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lupd_v
.Lupd_s:
	cmpq	%r10, %rax		/* scalar tail: while (j8 < NB) */
	jae	.Lnext_row
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%r8,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lupd_s
.Lnext_row:
	addq	%r10, %rbx		/* Ar += NB (next row of A)    */
	addq	$8, %r12		/* Tp++                        */
	cmpq	%r13, %rbx		/* more rows? (m >= 1: do-while) */
	jb	.Lrow

	/* ---------- Epilogue ---------- */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
