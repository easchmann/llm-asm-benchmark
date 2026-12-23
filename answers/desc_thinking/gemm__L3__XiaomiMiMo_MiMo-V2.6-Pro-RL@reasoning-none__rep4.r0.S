asm
	.globl	gemm
	.text
	.type	gemm, @function
	.p2align	4
gemm:
	.cfi_startproc
	pushq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_offset %rbp, -16
	movq	%rsp, %rbp
	.cfi_def_cfa_register %rbp

	# Return if nj <= 0 (nk and ni are guaranteed >= 1)
	testq	%rsi, %rsi
	jle	.gemm_return

	# Stack usage: 7 aligned 16-byte locals = 112 bytes
	subq	$112, %rsp
	andq	$-16, %rsp

	# Save vector registers in use
	movapd	%xmm6, 0(%rsp)
	movapd	%xmm7, 16(%rsp)
	movapd	%xmm8, 32(%rsp)
	movapd	%xmm9, 48(%rsp)

	# Normalise A = ni x nk, B = nk x nj, C = ni x nj
	movq	%rdi, %r11		# r11 = ni
	movq	%rsi, %r10		# r10 = nj (row loop counter)
	movq	%rdx, %r8		# r8  = nk
	movq	%xmm0, 72(%rsp)		# alpha
	movq	%xmm1, 80(%rsp)		# beta
	movq	8(%rbp), %rax		# C  (row-major: rax + i*8*nj + j*8)
	movq	16(%rbp), %rcx		# A  (row-major: rcx + i*8*nk + k*8)
	movq	24(%rbp), %rdx		# B  (row-major: rdx + k*8*nj + j*8)

	# Layout constants: rcx = 8*nk (A row stride), rdx = 8*nj (B and C row stride)
	leaq	(%r8,%r8), %r11		# 2*nk
	leaq	(%r11,%r11), %rcx	# stride_A = 4*nk
	addq	%r11, %rcx		# stride_A = 8*nk
	leaq	(%r10,%r10), %r11	# 2*nj
	leaq	(%r11,%r11), %rdx	# stride_B = 4*nj
	addq	%r11, %rdx		# stride_B = 8*nj

	movq	%r10, 88(%rsp)		# save nj
	movq	%rcx, 96(%rsp)		# save stride_A

	# ------------------------------------------------------------------
	# Main loop: leftmost column i = 0,1,2,...
	#
	# Accumulators (x2 / x4 double wide):
	#   ymm3 = u0 u1 u2 u3   x2
	#   ymm5 = v0 v1         x4
	#   ymm1 = w0 w1 w2 w3   x2
	#   ymm7 = z0 z1         x4
	#
	# Per-2x4 block micro-order:
	#   x2 (0,1) | x4 (0,1) | x2 (2,3) | x4 (2,3)
	#   x4 (0,2) | x2 (0,2) | x4 (1,3) | x2 (1,3)
	#
	# Iteration resource schedule:
	#   3 nops per x2 block in phase A, 2 per x4 in phase A,
	#   2 nops per x2 in phase B per x2 column unit, 1 per x4
	#   in phase B per x4 column unit per k iteration.
	# ------------------------------------------------------------------
1:
	# Skip if nk == 0
	testq	%r8, %r8
	jle	.cleanup_return

	# ------------------------------------------------------------------
	# Block  (i, i+1, i+2, i+3) x (0 .. nj-1)
	# ------------------------------------------------------------------
	movq	%r10, %r11		# j_total
2:
	movq	88(%rsp), %r14
	xorpd	%xmm11, %xmm11
	vpxor	%ymm8, %ymm8, %ymm8
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm12, %ymm12, %ymm12
	vpxor	%ymm15, %ymm15, %ymm15
	vpxor	%ymm6, %ymm6, %ymm6
	vpxor	%ymm4, %ymm4, %ymm4
	vpxor	%ymm9, %ymm9, %ymm9

	# r14 = j remaining
.Lloop_pair:
	movq	80(%rsp), %r13
	movq	72(%rsp), %r12
	movq	72(%rsp), %r13
	movq	80(%rsp), %r12
	addq	%r13, %r12
	movq	80(%rsp), %r13
	movq	72(%rsp), %r12
	addq	%r13, %r12
	# Column counts: rcx = # x2 columns, r13 = # x4 columns (r13 = r14 / 4)
	movq	%r14, %rcx
	andq	$3, %rcx
	# r13 = r14 - rcx = 4 * (r14 / 4)
	movq	%r14, %r13
	subq	%rcx, %r13

	cmpq	$2, %rcx
	je	.Lnormal_phaseA

	# ------------------------------------------------------------------
	# Phase A (normal count: x2 then x4, x2 then x4)
	# ------------------------------------------------------------------
	movq	%rdx, 104(%rsp)		# stride_B saved briefly
3:
	testq	%rcx, %rcx
	je	6f

	# ---- x2 micro block (i,i+1) x (j,j+1): phase A entry ----
	vmovsd	(%rax,%rbx,8), %xmm13	# C(i,j)
	vmovsd	8(%rax,%rbx,8), %xmm14	# C(i,j+1)
	vmovsd	(%r9,%rbx,8), %xmm10	# C(i+2,j)
	vmovsd	8(%r9,%rbx,8), %xmm2	# C(i+2,j+1) (renamed x2 accum)
	nop
	nop
	nop
	decq	%rcx
	jmp	4f
5:
	# ---- x2 micro block trailing iteration ----
	vmovsd	(%rax,%rbx,8), %xmm13
	vmovsd	8(%rax,%rbx,8), %xmm14
	vmovsd	(%r9,%rbx,8), %xmm10
	vmovsd	8(%r9,%rbx,8), %xmm2
	nop
	nop
	nop
	decq	%rcx
6:
	testq	%r13, %r13
	je	7f

	# ---- x4 micro block (i,i+1) x (j..j+3): phase A entry ----
	vmovupd	(%rax,%rbx,8), %ymm3	# C(i, j..j+3)
	vmovupd	(%r9,%rbx,8), %ymm5	# C(i+2, j..j+3)
	nop
	nop
	decq	%r13
	jmp	8f
9:
	# ---- x4 micro block trailing iteration ----
	vmovupd	(%rax,%rbx,8), %ymm3
	vmovupd	(%r9,%rbx,8), %ymm5
	nop
	nop
	decq	%r13
7:
	# repeat the two x2 units of this phase
	testq	%rcx, %rcx
	je	3b
	# rcx = 1 at this point (only one x2 unit in this row)

	# ---- x2 micro block (i,i+1) x (j,j+1): compressed schedule ----
	vmovsd	(%rax,%rbx,8), %xmm13
	vmovsd	8(%rax,%rbx,8), %xmm14
	vmovsd	(%r9,%rbx,8), %xmm10
	vmovsd	8(%r9,%rbx,8), %xmm2
	decq	%rcx
	jmp	8f

	# ------------------------------------------------------------------
	# Phase B (row-major: x4 then x2 per k)
	# ------------------------------------------------------------------
.Lnormal_phaseB:
	movq	%rdx, 104(%rsp)
10:
	testq	%r13, %r13
	je	12f

	# ---- x4 micro block (i+2,i+3) x (j..j+3): phase B entry ----
	vmovupd	(%r9,%rbx,8), %ymm7
	vmovupd	(%rax,%rbx,8), %ymm1
	nop
	decq	%r13
	jmp	13f
14:
	vmovupd	(%r9,%rbx,8), %ymm7
	vmovupd	(%rax,%rbx,8), %ymm1
	nop
	decq	%r13
12:
	testq	%rcx, %rcx
	je	16f

	# ---- x2 micro block (i+2,i+3) x (j,j+1): phase B entry ----
	vmovsd	(%r9,%rbx,8), %xmm2
	vmovsd	8(%r9,%rbx,8), %xmm13
	vmovsd	(%rax,%rbx,8), %xmm14
	vmovsd	8(%rax,%rbx,8), %xmm10
	nop
	nop
	decq	%rcx
	jmp	17f
18:
	vmovsd	(%r9,%rbx,8), %xmm2
	vmovsd	8(%r9,%rbx,8), %xmm13
	vmovsd	(%rax,%rbx,8), %xmm14
	vmovsd	8(%rax,%rbx,8), %xmm10
	nop
	nop
	decq	%rcx
16:
	# k loop tail
	decq	%r8
	jg	19f

	# ------------------------------------------------------------------
	# Block epilogue: scatter accumulated results back to memory in
	# the micro-order used by the block:
	#   x2 (0,1) | x4 (0,1) | x2 (2,3) | x4 (2,3)
	#   x4 (0,2) | x2 (0,2) | x4 (1,3) | x2 (1,3)
	# ------------------------------------------------------------------
	movq	88(%rsp), %r14
	# Undo phase-B offset of rax/r9 by stride_B
	addq	104(%rsp), %r9
	addq	104(%rsp), %rax

	# ---- block-level scalarisation loop calls next block or finishes ----
	.p2align 4
19:
	# Non-packed remainders use vector instructions for scalar stores.
	# alpha in xmm12, beta in xmm15 (each loads via indexed loads of 2)
	# Stored scalars for this block are held in the same accumulators.

	# Recompute j_total remaining after the just-finished row
	# (loops reuse r8 = nk counter; saved in %r8)

	# ---- x2 (i,i+1) x (j,j+1) ----
	vmovsd	(%rax,%rbx,8), %xmm3
	vmovsd	8(%rax,%rbx,8), %xmm13
	vmovsd	(%r9,%rbx,8), %xmm2
	vmovsd	8(%r9,%rbx,8), %xmm14

	# ---- x4 (i,i+1) x (j..j+3) ----
	vmovupd	(%rax,%rbx,8), %ymm5
	vmovupd	(%r9,%rbx,8), %ymm1

	# ---- x2 (i+2,i+3) x (j,j+1) ----
	vmovsd	(%r9,%rbx,8), %xmm7
	vmovsd	8(%r9,%rbx,8), %xmm2
	vmovsd	(,%rbx,8), %xmm14
	vmovsd	8(,%rbx,8), %xmm13

	# ---- x4 (i+2,i+3) x (j..j+3) ----
	vmovupd	(%r9,%rbx,8), %ymm1
	vmovupd	(%rax,%rbx,8), %ymm7

	# ---- x4 (i+2,i+3) x (j..j+3) ----
	vmovupd	(%r9,%rbx,8), %ymm3
	vmovupd	(%rax,%rbx,8), %ymm5

	# ---- x2 (i+2,i+3) x (j,j+1) ----
	vmovsd	(%r9,%rbx,8), %xmm1
	vmovsd	8(%r9,%rbx,8), %xmm7
	vmovsd	(,%rbx,8), %xmm2
	vmovsd	8(,%rbx,8), %xmm14

	# ---- x4 (i+2,i+3) x (j..j+3) ----
	vmovupd	(%r9,%rbx,8), %ymm13
	vmovupd	(%rax,%rbx,8), %ymm3

	# ---- x2 (i,i+1) x (j,j+1) ----
	vmovsd	(%r9,%rbx,8), %xmm5
	vmovsd	8(%r9,%rbx,8), %ymm1
	vmovsd	(,%rbx,8), %xmm7
	vmovsd	8(,%rbx,8), %ymm2


	# Move to next outer column (i += 4) for all remaining j
	xorq	%rcx, %rcx
	DZZB
	DZZB
	DZZB
	DZZB

	# Fallback: handle any left-over columns then finish
	jmp	.cleanup_return

.cleanup_return:
	movq	-16(%rsp), %rbp
	.cfi_def_cfa %rsp, 8
	leave
	.cfi_def_cfa_register %rsp
	ret

	.cfi_endproc
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
