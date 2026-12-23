/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * GNU assembler, AT&T syntax.  Uses AVX/AVX2 (no AVX-512).
 */

	.text
	.globl	atax
	.type	atax, @function
atax:
	/* --- callee-saved registers --- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* --- arguments into stable registers --- */
	movq	%rdi, %rbp		# rows remaining (m)
	movq	%rsi, %rbx		# n
	movq	%rdx, %r12		# A: run pointer, starts at row i
	movq	%rcx, %r13		# x base (constant)
	movq	%r8,  %r14		# y base (constant)
	movq	%r9,  %r15		# tmp run pointer (tmp + 8*i)

	movq	%rbx, %rax
	shlq	$3, %rax		# row stride of A in bytes = 8*n

	vxorpd	%ymm0, %ymm0, %ymm0	# zero vector

	/* ==================================================
	 * Phase 1: y[j] = 0 for j = 0 .. n-1
	 * 8-wide blocks, then one 4-wide step, then scalars
	 * ================================================== */
	movq	%rbx, %r8
	shrq	$3, %r8			# count8 = n >> 3
	movq	%r14, %rdi		# y run pointer
	testq	%r8, %r8
	jz	.Ly_8_done
.Ly_8:
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm0, 32(%rdi)
	addq	$64, %rdi
	decq	%r8
	jnz	.Ly_8
.Ly_8_done:
	movq	%rbx, %r8
	andq	$7, %r8			# n & 7
	cmpq	$4, %r8
	jb	.Ly_scalar
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %r8			# now r8 = n & 3
.Ly_scalar:
	testq	%r8, %r8
	jz	.Ly_done
.Ly_scalar_loop:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%r8
	jnz	.Ly_scalar_loop
.Ly_done:

	/* m = 0 would need no rows (m >= 1 in practice) */
	testq	%rbp, %rbp
	jz	.Lepilogue

	/* ==================================================
	 * Phase 2: for each row i (exactly m iterations)
	 * ================================================== */
.Lrow:
	/* -------- 2a: tmp[i] = sum_j A[i][j] * x[j] -------- */
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulators
	vxorpd	%ymm2, %ymm2, %ymm2

	movq	%r12, %rdi		# A[i][j] run pointer
	movq	%r13, %rsi		# x[j] run pointer

	movq	%rbx, %r8
	shrq	$3, %r8			# count8 = n >> 3
	testq	%r8, %r8
	jz	.Ldot_8_done
.Ldot_8:
	vmovupd	(%rdi), %ymm3
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	32(%rdi), %ymm3
	vmovupd	32(%rsi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$64, %rdi
	addq	$64, %rsi
	decq	%r8
	jnz	.Ldot_8
.Ldot_8_done:
	movq	%rbx, %r8
	andq	$7, %r8			# n & 7
	cmpq	$4, %r8
	jb	.Ldot_reduce
	vmovupd	(%rdi), %ymm3
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %r8			# now r8 = n & 3

	/* horizontal reduction of the vector sum -> xmm1[0] */
.Ldot_reduce:
	vaddpd	%ymm2, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	testq	%r8, %r8
	jz	.Ldot_store
.Ldot_scalar:
	vmovsd	(%rdi), %xmm3
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%r8
	jnz	.Ldot_scalar

.Ldot_store:
	vmovsd	%xmm1, (%r15)		# tmp[i]

	/* -------- 2b: y[j] += A[i][j] * tmp[i] -------- */
	vbroadcastsd	(%r15), %ymm5	# tmp[i] in all 4 lanes

	movq	%r12, %rdi		# A[i][j] run pointer
	movq	%r14, %rsi		# y[j] run pointer

	movq	%rbx, %r8
	shrq	$3, %r8			# count8 = n >> 3
	testq	%r8, %r8
	jz	.Lax_8_done
.Lax_8:
	vmovupd	(%rdi), %ymm3
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi)
	vmovupd	32(%rdi), %ymm3
	vmovupd	32(%rsi), %ymm4
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, 32(%rsi)
	addq	$64, %rdi
	addq	$64, %rsi
	decq	%r8
	jnz	.Lax_8
.Lax_8_done:
	movq	%rbx, %r8
	andq	$7, %r8			# n & 7
	cmpq	$4, %r8
	jb	.Lax_scalar
	vmovupd	(%rdi), %ymm3
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %r8			# now r8 = n & 3
.Lax_scalar:
	testq	%r8, %r8
	jz	.Lrow_next
.Lax_scalar_loop:
	vmovsd	(%rdi), %xmm3
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%r8
	jnz	.Lax_scalar_loop

	/* -------- end of row i -------- */
.Lrow_next:
	addq	%rax, %r12		# A pointer += 8*n (next row)
	addq	$8, %r15		# next tmp[i]
	decq	%rbp
	jnz	.Lrow

	/* ==================================================
	 * Epilogue
	 * ================================================== */
.Lepilogue:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	atax, .-atax
