/*
 * atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 *   tmp = A * x            (A is m x n, row-major: A[i*n + j])
 *   y   = A^T * tmp
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * SSE2 + AVX (256-bit) + AVX2-available instructions only; no AVX-512,
 * no FMA, no function calls.
 *
 * Register holds:
 *   %rbx = n, %rbp = m, %r12 = A, %r13 = x, %r14 = tmp, %r15 = y
 *   %rsi = a = n>>4, %r10 = b = (n&15)>>2, %r11 = c = n&3   (16a+4b+c = n)
 *   %rax = running loop counter (reloaded from the constants above)
 *   %rdx = walking pointer into A, %rcx = walking pointer into x (Phase A)
 *                              %rcx = A[0][j0] pointer (Phase B)
 *   %r9  = walking pointer into tmp, %r8 = walking pointer into y
 *   %rdi = inner row counter
 */

	.text
	.p2align 4
	.globl atax
	.type atax, @function
atax:
	.cfi_startproc

	/* ---- prologue: save callee-saved registers ---- */
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset %rbx, -16
	pushq	%rbp
	.cfi_def_cfa_offset 24
	.cfi_offset %rbp, -24
	pushq	%r12
	.cfi_def_cfa_offset 32
	.cfi_offset %r12, -32
	pushq	%r13
	.cfi_def_cfa_offset 40
	.cfi_offset %r13, -40
	pushq	%r14
	.cfi_def_cfa_offset 48
	.cfi_offset %r14, -48
	pushq	%r15
	.cfi_def_cfa_offset 56
	.cfi_offset %r15, -56

	/* ---- move arguments into callee-saved registers ---- */
	movq	%rsi, %rbx		/* rbx = n                        */
	movq	%rdi, %rbp		/* rbp = m                        */
	movq	%rdx, %r12		/* r12 = A                        */
	movq	%rcx, %r13		/* r13 = x                        */
	movq	%r9,  %r14		/* r14 = tmp                      */
	movq	%r8,  %r15		/* r15 = y                        */

	/* ---- derived loop counts (runtime, for any n >= 1) ---- */
	movq	%rbx, %rsi
	shrq	$4, %rsi		/* a = n >> 4      (16-wide)      */
	movq	%rbx, %r10
	andq	$15, %r10
	shrq	$2, %r10		/* b = (n & 15) >> 2  (4-wide)    */
	movq	%rbx, %r11
	andq	$3, %r11		/* c = n & 3        (scalar)      */

	/* =====================================================================
	 * PHASE A:  tmp[i] = sum_j A[i,j] * x[j]      for i = 0 .. m-1
	 * =====================================================================
	 * rdx walks down the rows of A; since 16a + 4b + c = n, it advances
	 * exactly 8*n bytes per row, i.e. it already points at the next row.
	 */
	movq	%r12, %rdx		/* rdx = &A[0][0]                 */
	movq	%r14, %r9		/* r9  = &tmp[0]                  */
	movq	%rbp, %rdi		/* rdi = m (row counter)          */

	.p2align 4
La_row:
	movq	%r13, %rcx		/* rcx = &x[0]  (reset per row)   */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm12, %ymm12, %ymm12	/* scalar tail accumulator       */

	/* --- 16 doubles per iteration --- */
	movq	%rsi, %rax
	testq	%rax, %rax
	jz	La_fold
	.p2align 4
La16:
	vmovupd	0(%rdx), %ymm8
	vmulpd	0(%rcx), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmovupd	32(%rdx), %ymm9
	vmulpd	32(%rcx), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmovupd	64(%rdx), %ymm10
	vmulpd	64(%rcx), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmovupd	96(%rdx), %ymm11
	vmulpd	96(%rcx), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3
	addq	$128, %rdx
	addq	$128, %rcx
	decq	%rax
	jnz	La16

	/* fold the four accumulators */
La_fold:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	/* --- 4 doubles per iteration --- */
	movq	%r10, %rax
	testq	%rax, %rax
	jz	La1t
	.p2align 4
La4:
	vmovupd	(%rdx), %ymm8
	vmulpd	(%rcx), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	addq	$32, %rdx
	addq	$32, %rcx
	decq	%rax
	jnz	La4

	/* --- 1 double per iteration --- */
La1t:
	movq	%r11, %rax
	testq	%rax, %rax
	jz	La_red
La1:
	vmovsd	(%rdx), %xmm8
	vmulsd	(%rcx), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm12, %xmm12
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jnz	La1

	/* --- horizontal reduction of ymm0 plus scalar tail -> tmp[i] --- */
La_red:
	vextractf128	$1, %ymm0, %xmm4	/* xmm4 = (c, d)               */
	vaddpd	%xmm4, %xmm0, %xmm8		/* (a+c, b+d)                  */
	vpermilpd $1, %xmm8, %xmm4		/* (b+d, a+c)                  */
	vaddsd	%xmm4, %xmm8, %xmm8		/* a+b+c+d                     */
	vaddsd	%xmm12, %xmm8, %xmm8		/* + scalar tail sum           */
	vmovsd	%xmm8, (%r9)
	addq	$8, %r9
	decq	%rdi
	jnz	La_row

	/* =====================================================================
	 * PHASE B:  y[j] = sum_i A[i,j] * tmp[i]      for j = 0 .. n-1
	 * =====================================================================
	 * Outer loop runs over column blocks, inner loop over rows, so that each
	 * element of A is read exactly once and tmp (m doubles) is re-read once
	 * per column block.
	 *
	 * B0: y is output only and every element is written below; the explicit
	 *     zeroing is kept for totality (cheap, m*n dominates).
	 */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r15, %r8
	movq	%rbx, %rax
	shrq	$2, %rax		/* n >> 2 vector stores           */
	testq	%rax, %rax
	jz	Lw2
Lw1:
	vmovupd	%ymm0, (%r8)
	addq	$32, %r8
	decq	%rax
	jnz	Lw1
Lw2:
	movq	%rbx, %rax
	andq	$3, %rax		/* n & 3 scalar stores            */
	testq	%rax, %rax
	jz	Lb_setup
Lw3:
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	decq	%rax
	jnz	Lw3

Lb_setup:
	movq	%r12, %rcx		/* rcx = &A[0][j0]                */
	movq	%r15, %r8		/* r8  = &y[j0]                   */

	/* ---- B1: blocks of 16 columns ---- */
	movq	%rsi, %rax		/* a blocks of 16 columns         */
	testq	%rax, %rax
	jz	Lb2
	.p2align 4
Lb1:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	%rcx, %rdx		/* walking row pointer            */
	movq	%r14, %r9		/* walking tmp pointer            */
	movq	%rbp, %rdi		/* m rows                         */
Lb1i:
	vbroadcastsd	(%r9), %ymm8		/* tmp[i]                       */
	vmovupd	0(%rdx), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmovupd	64(%rdx), %ymm6
	vmovupd	96(%rdx), %ymm7
	vmulpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm8, %ymm5, %ymm5
	vmulpd	%ymm8, %ymm6, %ymm6
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$8, %r9
	leaq	(%rdx,%rbx,8), %rdx	/* rdx += 8*n (next row)        */
	decq	%rdi
	jnz	Lb1i
	vmovupd	%ymm0, 0(%r8)
	vmovupd	%ymm1, 32(%r8)
	vmovupd	%ymm2, 64(%r8)
	vmovupd	%ymm3, 96(%r8)
	addq	$128, %rcx
	addq	$128, %r8
	decq	%rax
	jnz	Lb1

	/* ---- B2: blocks of 4 columns ---- */
Lb2:
	testq	%r10, %r10
	jz	Lb3
	.p2align 4
Lb2l:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rdx
	movq	%r14, %r9
	movq	%rbp, %rdi
Lb2i:
	vbroadcastsd	(%r9), %ymm8
	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$8, %r9
	leaq	(%rdx,%rbx,8), %rdx
	decq	%rdi
	jnz	Lb2i
	vmovupd	%ymm0, (%r8)
	addq	$32, %rcx
	addq	$32, %r8
	decq	%r10
	jnz	Lb2l

	/* ---- B3: scalar tail columns ---- */
Lb3:
	testq	%r11, %r11
	jz	Ldone
	.p2align 4
Lb3l:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rcx, %rdx
	movq	%r14, %r9
	movq	%rbp, %rdi
Lb3i:
	vmovsd	(%rdx), %xmm4
	vmulsd	(%r9), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %r9
	leaq	(%rdx,%rbx,8), %rdx
	decq	%rdi
	jnz	Lb3i
	vmovsd	%xmm0, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r11
	jnz	Lb3l

Ldone:
	/* ---- epilogue ---- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.cfi_endproc

	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
