/* mm3 — x86-64 (System V AMD64, Linux), GNU assembler, AT&T syntax.
 *
 *   E = A(ni x nk) * B(nk x nj)
 *   F = C(nj x nm) * D(nm x nl)
 *   G = E(ni x nj) * F(nj x nl)
 *
 * All matrices are row-major.  E and F may be used as scratch.  The work is
 * done by one generic kernel  out(M x N) = left(M x K) * right(K x N),
 * instantiated three times.  For every output element the products and
 * additions are executed strictly in the order k = 0 .. K-1 with separate
 * vmul* and vadd* (no FMA, no re-association), matching the C source exactly.
 *
 * On entry:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   8(rsp) = A, 16(rsp) = B, 24(rsp) = F,
 *   32(rsp) = C, 40(rsp) = D, 48(rsp) = G
 *
 * Frame after the prologue (6 pushes = 48 bytes + one 8-byte slot = 56 bytes):
 *    0(%rsp) = E (homed here),  64(%rsp) = A,  72(%rsp) = B,
 *   80(%rsp) = F, 88(%rsp) = C, 96(%rsp) = D, 104(%rsp) = G
 *
 * Callee-saved registers rbx, r12, r13, r14, r15 and rbp are preserved.
 */

	.text

/*----------------------------------------------------------------------
 * GEMM MREG KREG NREG LBASE RBASE OBASE
 *   OBASE(M x N) = LBASE(M x K) * RBASE(K x N)   (row-major)
 * Register use:
 *   r8  = 8*K   (row stride of the left operand)
 *   r9  = 8*N   (row stride of the right operand and of the output)
 *   r10 = &left[i,0],  rax = &out[i,0],  r11 = right base
 *   rbp = rows remaining,  rcx = byte offset of column j inside the row
 *   rsi = &left[i,k],  rdi = &right[k,j],  rdx = k counter (and loop bounds)
 *--------------------------------------------------------------------*/
	.macro GEMM MREG, KREG, NREG, LBASE, RBASE, OBASE
	leaq	0(,\KREG,8), %r8		/* r8 = 8*K */
	leaq	0(,\NREG,8), %r9		/* r9 = 8*N */
	movq	\LBASE, %r10
	movq	\RBASE, %r11
	movq	\OBASE, %rax
	movq	\MREG, %rbp

.L\@_row:
	xorl	%ecx, %ecx

	/* ---- phase A: groups of 16 columns (4 ymm accumulators) ---- */
	movq	%r9, %rdx
	andq	$-128, %rdx			/* (N & ~15)*8 */
	jz	.L\@_phaseB
.L\@_a_grp:
	movq	%r10, %rsi
	leaq	(%r11,%rcx), %rdi
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	\KREG, %rdx
.L\@_a_k:
	vbroadcastsd	(%rsi), %ymm4
	vmulpd	(%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rsi
	addq	%r9, %rdi
	decq	%rdx
	jnz	.L\@_a_k
	vmovupd	%ymm0, (%rax,%rcx)
	vmovupd	%ymm1, 32(%rax,%rcx)
	vmovupd	%ymm2, 64(%rax,%rcx)
	vmovupd	%ymm3, 96(%rax,%rcx)
	addq	$128, %rcx
	movq	%r9, %rdx
	andq	$-128, %rdx
	cmpq	%rcx, %rdx
	ja	.L\@_a_grp

	/* ---- phase B: remaining 4 column tiles ---- */
.L\@_phaseB:
	movq	%r9, %rdx
	andq	$-32, %rdx			/* (N & ~3)*8 */
	cmpq	%rcx, %rdx
	jbe	.L\@_phaseC
.L\@_b_tile:
	movq	%r10, %rsi
	leaq	(%r11,%rcx), %rdi
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	\KREG, %rdx
.L\@_b_k:
	vbroadcastsd	(%rsi), %ymm4
	vmulpd	(%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$8, %rsi
	addq	%r9, %rdi
	decq	%rdx
	jnz	.L\@_b_k
	vmovupd	%ymm0, (%rax,%rcx)
	addq	$32, %rcx
	movq	%r9, %rdx
	andq	$-32, %rdx
	cmpq	%rcx, %rdx
	ja	.L\@_b_tile

	/* ---- phase C: scalar tail, N & 3 columns ---- */
.L\@_phaseC:
	cmpq	%rcx, %r9
	jbe	.L\@_rowend
.L\@_c_col:
	movq	%r10, %rsi
	leaq	(%r11,%rcx), %rdi
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	\KREG, %rdx
.L\@_c_k:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdi), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	$8, %rsi
	addq	%r9, %rdi
	decq	%rdx
	jnz	.L\@_c_k
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	%rcx, %r9
	ja	.L\@_c_col

.L\@_rowend:
	addq	%r8, %r10			/* next row of left  */
	addq	%r9, %rax			/* next row of out   */
	decq	%rbp
	jnz	.L\@_row
	.endm

/*--------------------------------------------------------------------*/
	.globl	mm3
	.type	mm3, @function
	.p2align 4
mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$8, %rsp

	movq	%r9, 0(%rsp)			/* home E */
	movq	%rdi, %r15			/* ni */
	movq	%rsi, %r14			/* nj */
	movq	%rdx, %r13			/* nk */
	movq	%rcx, %r12			/* nl */
	movq	%r8,  %rbx			/* nm */

	/* E(ni x nj) = A(ni x nk) * B(nk x nj) */
	GEMM	%r15, %r13, %r14, 64(%rsp), 72(%rsp), 0(%rsp)

	/* F(nj x nl) = C(nj x nm) * D(nm x nl) */
	GEMM	%r14, %rbx, %r12, 88(%rsp), 96(%rsp), 80(%rsp)

	/* G(ni x nl) = E(ni x nj) * F(nj x nl) */
	GEMM	%r15, %r14, %r12, 0(%rsp), 80(%rsp), 104(%rsp)

	vzeroupper
	addq	$8, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
