	.text
	.globl	atax
	.type	atax, @function
atax:
	# System V AMD64 ABI:
	#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	#
	# The result is bit-identical to the reference C loops:
	#   * every product is rounded once and every sum is rounded once
	#     (no FMA is used anywhere),
	#   * the dot product accumulates strictly in increasing j order,
	#     exactly as the scalar reference does.
	# Only operations whose per-element results are mutually independent
	# (zeroing y and the y-update) are vectorised; those are exact.
	#
	# No function is called. Only caller-saved registers are used, so no
	# register save/restore is required.

	# ---------------------------------------------------------------
	# y[j] = 0.0, j = 0 .. n-1
	# ---------------------------------------------------------------
	vpxor	%xmm0, %xmm0, %xmm0		# ymm0 = 0.0 (VEX: upper half cleared)
	movq	%r8, %rax			# rax = &y[0]
	movq	%rsi, %r10			# r10 = n
	.p2align 4
.Lzero4:
	cmpq	$4, %r10
	jb	.Lzero_rem
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r10
	jmp	.Lzero4
.Lzero_rem:
	testq	%r10, %r10
	jz	.Lzero_end
.Lzero1:
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r10
	jnz	.Lzero1
.Lzero_end:

	testq	%rdi, %rdi			# nothing to do if m == 0
	jz	.Ldone

	# ---------------------------------------------------------------
	# for i = 0 .. m-1
	# ---------------------------------------------------------------
	.p2align 4
.Lrow:
	# ---- tmp[i] = sum_j A[i][j] * x[j]  (accumulated in order) ----
	vpxor	%xmm0, %xmm0, %xmm0		# acc = 0.0
	movq	%rdx, %rax			# rax = &A[i][0]
	movq	%rcx, %r11			# r11 = &x[0]
	movq	%rsi, %r10			# r10 = n
	.p2align 4
.Ldot4:
	cmpq	$4, %r10
	jb	.Ldot_rem
	vmovsd	(%r11), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1		# A[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0		# acc += ...
	vmovsd	8(%r11), %xmm1
	vmulsd	8(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%r11), %xmm1
	vmulsd	16(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	24(%r11), %xmm1
	vmulsd	24(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$32, %rax
	addq	$32, %r11
	subq	$4, %r10
	jmp	.Ldot4
.Ldot_rem:
	testq	%r10, %r10
	jz	.Ldot_end
.Ldot1:
	vmovsd	(%r11), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	addq	$8, %r11
	decq	%r10
	jnz	.Ldot1
.Ldot_end:
	vmovsd	%xmm0, (%r9)			# tmp[i] = acc

	# ---- y[j] += A[i][j] * tmp[i] ----
	vbroadcastsd (%r9), %ymm2		# t = tmp[i] in all four lanes
	movq	%rdx, %rax			# rax = &A[i][0]
	movq	%r8, %r11			# r11 = &y[0]
	movq	%rsi, %r10			# r10 = n
	.p2align 4
.Ly4:
	cmpq	$4, %r10
	jb	.Ly_rem
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3		# A[i][j..j+3] * t
	vaddpd	(%r11), %ymm3, %ymm3		# + y[j..j+3]
	vmovupd	%ymm3, (%r11)
	addq	$32, %rax
	addq	$32, %r11
	subq	$4, %r10
	jmp	.Ly4
.Ly_rem:
	cmpq	$2, %r10
	jb	.Ly1_chk
	vmovupd	(%rax), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	(%r11), %xmm3, %xmm3
	vmovupd	%xmm3, (%r11)
	addq	$16, %rax
	addq	$16, %r11
	subq	$2, %r10
.Ly1_chk:
	testq	%r10, %r10
	jz	.Ly_end
.Ly1:
	vmulsd	(%rax), %xmm2, %xmm3		# A[i][j] * t
	vaddsd	(%r11), %xmm3, %xmm3		# + y[j]
	vmovsd	%xmm3, (%r11)
	addq	$8, %rax
	addq	$8, %r11
	decq	%r10
	jnz	.Ly1
.Ly_end:

	leaq	(%rdx, %rsi, 8), %rdx		# A += n   (next row)
	addq	$8, %r9				# &tmp[i+1]
	decq	%rdi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
