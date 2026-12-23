/* heat3d(tsteps, n, A, B) — 3D heat-equation stencil updates, x86-64, GNU as.
 *
 *   (i,j,k) element of an n x n x n array X is at X[(i*n + j)*n + k]
 *   (last index fastest, so k has unit stride).
 *
 * Each tstep: sweep A -> B, then sweep B -> A, for interior points only.
 *   D[i][j][k] = S[i][j][k] + 0.125 * (sum of 6 axial neighbours - 6*centre)
 *              = 0.125 * ( sum_of_6_neighbours + 2*centre )
 * Implemented as 2*tsteps alternating sweeps (A->B, B->A, ...), which is
 * exactly the same thing and returns with the roles of A and B unchanged.
 *
 * Uses AVX2 (256-bit, 4 doubles per vector) along the unit-stride k axis,
 * unaligned loads/stores everywhere (nothing is assumed to be aligned),
 * SSE2 scalars for the k tail.  No calls, no AVX-512, no FMA.
 */

	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align 4

heat3d:
	.cfi_startproc
	/* -- saved registers, then 40 padding bytes so that rsp == 0 (mod 16) -- */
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
	subq	$40, %rsp
	.cfi_def_cfa_offset 96

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */

	/* defensive guards: tsteps >= 1 and n >= 3 */
	cmpq	$1, %rdi
	jl	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	/* constant 0.125 : b0011 1111 1100 0000 ... */
	movabsq	$0x3FC0000000000000, %rax
	vmovq	%rax, %xmm13
	vbroadcastsd	%xmm13, %ymm15		/* %ymm15 = 0.125 x4 */

	leaq	(,%rsi,8), %rbx			/* %rbx  = 8*n    (stride_j) */
	movq	%rbx, %r12
	imulq	%rsi, %r12			/* %r12  = 8*n*n  (stride_i) */
	leaq	-2(%rsi), %rbp			/* %rbp  = N2 = n-2 */
	movq	%rdx, %r13			/* %r13  = current source (A) */
	movq	%rcx, %r14			/* %r14  = current destination (B) */
	leaq	(%rdi,%rdi), %r15		/* %r15  = 2*tsteps sweeps */

	/* stack slots: -8: i counter, -16: pplaneS, -24: pplaneD */

.Lsweep:
	movq	%rbp, -8(%rsp)			/* i counter = N2 */
	leaq	(%r13,%r12), %rax		/* pplaneS = src + 1*stride_i */
	movq	%rax, -16(%rsp)
	leaq	(%r14,%r12), %rax		/* pplaneD = dst + 1*stride_i */
	movq	%rax, -24(%rsp)

	.p2align 4
.Lplane:
	movq	-16(%rsp), %rax
	addq	%rbx, %rax			/* %rax = prow = S[i][j=1][0] */
	movq	-24(%rsp), %rdx
	addq	%rbx, %rdx			/* %rdx = pdst = D[i][j=1][0] */
	movq	%rbp, %rdi			/* j counter = N2 */

	.p2align 4
.Lrow:
	/* per-row neighbour row pointers */
	leaq	(%rax,%rbx), %r8		/* S[i][j+1][0] */
	movq	%rax, %r9
	subq	%rbx, %r9			/* S[i][j-1][0] */
	leaq	(%rax,%r12), %r10		/* S[i+1][j][0] */
	movq	%rax, %r11
	subq	%r12, %r11			/* S[i-1][j][0] */

	/* ---------------- vector part: 4 doubles per step ---------------- */
	movq	%rbp, %rsi
	shrq	$2, %rsi			/* vector steps = N2 >> 2 */
	movq	$8, %rcx			/* byte offset of k = 1 */
	testq	%rsi, %rsi
	jz	.Lvec_done

	.p2align 4
.Lvec:
	vmovupd	(%rax,%rcx), %ymm0		/* centre */
	vmovupd	-8(%rax,%rcx), %ymm1		/* k-1 */
	vmovupd	8(%rax,%rcx), %ymm2		/* k+1 */
	vmovupd	(%r9,%rcx), %ymm3		/* j-1 */
	vmovupd	(%r8,%rcx), %ymm4		/* j+1 */
	vmovupd	(%r11,%rcx), %ymm5		/* i-1 */
	vmovupd	(%r10,%rcx), %ymm6		/* i+1 */
	vaddpd	%ymm2, %ymm1, %ymm1		/* (k-1)+(k+1) */
	vaddpd	%ymm4, %ymm3, %ymm3		/* (j-1)+(j+1) */
	vaddpd	%ymm6, %ymm5, %ymm5		/* (i-1)+(i+1) */
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1		/* sum of 6 neighbours */
	vaddpd	%ymm0, %ymm0, %ymm0		/* 2*centre */
	vaddpd	%ymm0, %ymm1, %ymm1		/* sum6 + 2*centre */
	vmulpd	%ymm15, %ymm1, %ymm1		/* * 0.125 */
	vmovupd	%ymm1, (%rdx,%rcx)
	addq	$32, %rcx
	decq	%rsi
	jnz	.Lvec

.Lvec_done:
	/* ---------------- tail: (N2 & 3) scalar elements ---------------- */
	movq	%rbp, %rsi
	andq	$3, %rsi			/* remainder of k */
	testq	%rsi, %rsi
	jz	.Lrow_next

	.p2align 4
.Lscalar:
	vmovsd	(%rax,%rcx), %xmm0
	vmovsd	-8(%rax,%rcx), %xmm1
	vmovsd	8(%rax,%rcx), %xmm2
	vmovsd	(%r9,%rcx), %xmm3
	vmovsd	(%r8,%rcx), %xmm4
	vmovsd	(%r11,%rcx), %xmm5
	vmovsd	(%r10,%rcx), %xmm6
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx)
	addq	$8, %rcx
	decq	%rsi
	jnz	.Lscalar

.Lrow_next:
	addq	%rbx, %rax			/* next j row of the source */
	addq	%rbx, %rdx			/* next j row of the destination */
	decq	%rdi
	jnz	.Lrow

	/* next i plane */
	movq	-16(%rsp), %rax
	addq	%r12, %rax
	movq	%rax, -16(%rsp)
	movq	-24(%rsp), %rax
	addq	%r12, %rax
	movq	%rax, -24(%rsp)
	decq	-8(%rsp)
	jnz	.Lplane

	/* swap source <-> destination for the next sweep */
	movq	%r13, %rax
	movq	%r14, %r13
	movq	%rax, %r14
	decq	%r15
	jnz	.Lsweep

.Lreturn:
	addq	$40, %rsp
	.cfi_def_cfa_offset 56
	popq	%r15
	.cfi_def_cfa_offset 48
	.cfi_restore %r15
	popq	%r14
	.cfi_def_cfa_offset 40
	.cfi_restore %r14
	popq	%r13
	.cfi_def_cfa_offset 32
	.cfi_restore %r13
	popq	%r12
	.cfi_def_cfa_offset 24
	.cfi_restore %r12
	popq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_restore %rbp
	popq	%rbx
	.cfi_def_cfa_offset 8
	.cfi_restore %rbx
	ret
	.cfi_endproc

	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
