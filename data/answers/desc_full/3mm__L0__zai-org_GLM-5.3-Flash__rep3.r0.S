/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 * Computes E = A*B (ni x nk times nk x nj),
 *          F = C*D (nj x nm times nm x nl), then
 *          G = E*F (ni x nj times nj x nl).
 *
 * All matrices row-major, doubles. Uses AVX2 (vbroadcastsd) plus plain
 * AVX arithmetic. The j dimension is processed in blocks of 24 columns
 * (6 ymm accumulators), then single 4-wide vectors, then a scalar tail,
 * so arbitrary runtime sizes are handled.
 */

	.text
	.globl	mm3
	.type	mm3, @function

/*
 * MATMUL name, OUTslot, Mslot, Nslot, ROW, COL, DEP, LDO, LDM, LDN
 *
 * OUT[i*ldo + j] = sum_k M[i*ldm + k] * N[k*ldn + j]
 * ROW/COL/DEP/LDO/LDM/LDN are 64-bit registers holding the dimensions
 * (in elements).  The pointer slots are stack memory operands.
 *
 * Register usage inside the macro:
 *   %r10  row index i
 *   %r9   byte offset of current column within the output row
 *   %r15  remaining columns in the current row
 *   %rsi  output row pointer
 *   %rdi  M row pointer (kept; %rdx is the advancing copy)
 *   %rax  advancing N row pointer, %rcx k counter
 *   ymm0-5 accumulators, ymm6 broadcast, ymm7 temp
 */
.macro MATMUL name, OUT, Ms, Ns, ROW, COL, DEP, LDO, LDM, LDN
	xorl	%r10d, %r10d
	testq	\ROW, \ROW
	je	.L\name\()done
.L\name\()rows:
	/* %rsi = OUT + i*LDO, %rdi = M + i*LDM (element offsets -> bytes) */
	movq	\OUT, %rsi
	movq	%r10, %rax
	imulq	\LDO, %rax
	leaq	(%rsi,%rax,8), %rsi
	movq	\Ms, %rdi
	movq	%r10, %rax
	imulq	\LDM, %rax
	leaq	(%rdi,%rax,8), %rdi
	xorl	%r9d, %r9d
	movq	\COL, %r15
.L\name\()blk:
	cmpl	$24, %r15
	jl	.L\name\()vec
	/* ---- full block of 24 columns: 6 accumulators ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	movq	\Ns, %rax
	addq	%r9, %rax
	movq	%rdi, %rdx
	movq	\DEP, %rcx
.L\name\()k24:
	vbroadcastsd	(%rdx), %ymm6
	vmovupd	(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	64(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmovupd	96(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	128(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	vmovupd	160(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$8, %rdx
	leaq	(%rax,\LDN,8), %rax
	subq	$1, %rcx
	jne	.L\name\()k24
	vmovupd	%ymm0, (%rsi,%r9)
	vmovupd	%ymm1, 32(%rsi,%r9)
	vmovupd	%ymm2, 64(%rsi,%r9)
	vmovupd	%ymm3, 96(%rsi,%r9)
	vmovupd	%ymm4, 128(%rsi,%r9)
	vmovupd	%ymm5, 160(%rsi,%r9)
	addq	$192, %r9
	subq	$24, %r15
	jmp	.L\name\()blk
.L\name\()vec:
	cmpl	$4, %r15
	jl	.L\name\()tail
	/* ---- one 4-wide vector of columns ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	\Ns, %rax
	addq	%r9, %rax
	movq	%rdi, %rdx
	movq	\DEP, %rcx
.L\name\()kv:
	vbroadcastsd	(%rdx), %ymm6
	vmovupd	(%rax), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	addq	$8, %rdx
	leaq	(%rax,\LDN,8), %rax
	subq	$1, %rcx
	jne	.L\name\()kv
	vmovupd	%ymm0, (%rsi,%r9)
	addq	$32, %r9
	subq	$4, %r15
	jmp	.L\name\()vec
.L\name\()tail:
	testq	%r15, %r15
	je	.L\name\()nextrow
	/* ---- scalar tail, one column at a time ---- */
.L\name\()sc:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	\Ns, %rax
	addq	%r9, %rax
	movq	%rdi, %rdx
	movq	\DEP, %rcx
.L\name\()ks:
	vmovsd	(%rdx), %xmm1
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	leaq	(%rax,\LDN,8), %rax
	subq	$1, %rcx
	jne	.L\name\()ks
	vmovsd	%xmm0, (%rsi,%r9)
	addq	$8, %r9
	subq	$1, %r15
	jne	.L\name\()sc
.L\name\()nextrow:
	addq	$1, %r10
	cmpq	\ROW, %r10
	jne	.L\name\()rows
.L\name\()done:
.endm

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%r9, (%rsp)		/* save E pointer            */

	movq	%rdi, %rbx		/* %rbx = ni                 */
	movq	%rsi, %rbp		/* %rbp = nj                 */
	movq	%rdx, %r12		/* %r12 = nk                 */
	movq	%rcx, %r13		/* %r13 = nl                 */
	movq	%r8,  %r14		/* %r14 = nm                 */

	/*
	 * Stack map (relative to %rsp after prologue):
	 *   (%rsp)      saved E pointer
	 *   64(%rsp)    A    72(%rsp) B     80(%rsp) F
	 *   88(%rsp)    C    96(%rsp) D    104(%rsp) G
	 */

	/* E = A * B : rows=ni, cols=nj, depth=nk, ld(E)=nj, ld(A)=nk, ld(B)=nj */
	MATMUL 1, 0(%rsp), 64(%rsp), 72(%rsp), %rbx, %rbp, %r12, %rbp, %r12, %rbp

	/* F = C * D : rows=nj, cols=nl, depth=nm, ld(F)=nl, ld(C)=nm, ld(D)=nl */
	MATMUL 2, 80(%rsp), 88(%rsp), 96(%rsp), %rbp, %r13, %r14, %r13, %r14, %r13

	/* G = E * F : rows=ni, cols=nl, depth=nj, ld(G)=nl, ld(E)=nj, ld(F)=nl */
	MATMUL 3, 104(%rsp), 0(%rsp), 80(%rsp), %rbx, %r13, %rbp, %r13, %rbp, %r13

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
