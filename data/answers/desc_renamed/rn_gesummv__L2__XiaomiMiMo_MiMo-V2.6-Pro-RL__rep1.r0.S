# ----------------------------------------------------------------------------
#  void combo_matvec(double *out, const double *Q, double b2, long n,
#                    double *work, const double *P, double a1, const double *xv);
#
#  Computes   out = a1 * P * xv  +  b2 * Q * xv     (out written only)
#
#  SysV AMD64:    rdi = out , rsi = Q , xmm0 = b2 , rdx = n
#                 rcx = work, r8  = P , xmm1 = a1 , r9  = xv
#
#  P and Q are n x n, column-major: element (i,j) is at j*n + i.
#  Hence, for one column j the entries P[0,j], P[1,j], ... are contiguous,
#  so the column loop walks sequentially through both matrices.
#
#    out[i] = sum_j ( a1*P[i,j] + b2*Q[i,j] ) * xv[j]
#
#  The summation runs over j = 0 .. n-1 using AVX (4 doubles) with
#  SSE2/AVX 2-wide and scalar tails.  'work' is not needed for this scheme.
# ----------------------------------------------------------------------------

	.text
	.p2align 4,,15
	.globl	combo_matvec
	.type	combo_matvec, @function

combo_matvec:
	# ---- zero out[0 .. n-1] (it accumulates) -------------------------
	vxorpd	%ymm5, %ymm5, %ymm5		# zero vector

	movq	%rdi, %rax			# out pointer
	movq	%rdx, %rcx			# elements left

.Lzero4:
	cmpq	$4, %rcx
	jl	.Lzero2
	vmovupd	%ymm5, (%rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Lzero4

.Lzero2:
	cmpq	$2, %rcx
	jl	.Lzero1
	vmovupd	%xmm5, (%rax)
	addq	$16, %rax
	subq	$2, %rcx

.Lzero1:
	testq	%rcx, %rcx
	jz	.Lzero_done
	vmovsd	%xmm5, (%rax)
.Lzero_done:

	movq	%rdx, %r11			# columns left
	testq	%r11, %r11
	jz	.Ldone

	# ---- outer loop: one column j of P and one of Q ------------------
.Lcol:
	vmovsd	(%r9), %xmm2			# x = xv[j]
	addq	$8, %r9
	vmulsd	%xmm1, %xmm2, %xmm3		# s1 = a1 * x
	vmulsd	%xmm0, %xmm2, %xmm2		# s2 = b2 * x
	vbroadcastsd %xmm3, %ymm3		# s1 broadcast over 4 lanes
	vbroadcastsd %xmm2, %ymm2		# s2 broadcast over 4 lanes

	movq	%rdi, %rax			# out row pointer
	movq	%rdx, %rcx			# rows left in this column

	# ---- 8 rows per iteration ---------------------------------------
.Lrow8:
	cmpq	$8, %rcx
	jl	.Lrow4
	vmovupd	(%r8), %ymm5			# P[i  :i+3 , j]
	vmovupd	32(%r8), %ymm7			# P[i+4:i+7 , j]
	vmovupd	(%rsi), %ymm6			# Q[i  :i+3 , j]
	vmovupd	32(%rsi), %ymm8			# Q[i+4:i+7 , j]

	vmulpd	%ymm5, %ymm3, %ymm5		# s1 * P
	vmulpd	%ymm7, %ymm3, %ymm7
	vmulpd	%ymm6, %ymm2, %ymm6		# s2 * Q
	vmulpd	%ymm8, %ymm2, %ymm8

	vaddpd	%ymm6, %ymm5, %ymm5		# s1*P + s2*Q
	vaddpd	%ymm8, %ymm7, %ymm7

	vaddpd	(%rax), %ymm5, %ymm5		# out += ...
	vaddpd	32(%rax), %ymm7, %ymm7

	vmovupd	%ymm5, (%rax)
	vmovupd	%ymm7, 32(%rax)

	addq	$64, %r8
	addq	$64, %rsi
	addq	$64, %rax
	subq	$8, %rcx
	jmp	.Lrow8

	# ---- 4 rows -----------------------------------------------------
.Lrow4:
	cmpq	$4, %rcx
	jl	.Lrow2
	vmovupd	(%r8), %ymm5
	vmovupd	(%rsi), %ymm6
	vmulpd	%ymm5, %ymm3, %ymm5
	vmulpd	%ymm6, %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vaddpd	(%rax), %ymm5, %ymm5
	vmovupd	%ymm5, (%rax)
	addq	$32, %r8
	addq	$32, %rsi
	addq	$32, %rax
	subq	$4, %rcx

	# ---- 2 rows (SSE, uses the low halves of the broadcasts) ---------
.Lrow2:
	cmpq	$2, %rcx
	jl	.Lrow1
	vmovupd	(%r8), %xmm5
	vmovupd	(%rsi), %xmm6
	vmulpd	%xmm5, %xmm3, %xmm5
	vmulpd	%xmm6, %xmm2, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vaddpd	(%rax), %xmm5, %xmm5
	vmovupd	%xmm5, (%rax)
	addq	$16, %r8
	addq	$16, %rsi
	addq	$16, %rax
	subq	$2, %rcx

	# ---- 1 row ------------------------------------------------------
.Lrow1:
	testq	%rcx, %rcx
	jz	.Lrow_done
	vmovsd	(%r8), %xmm5
	vmovsd	(%rsi), %xmm6
	vmulsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	(%rax), %xmm5, %xmm5
	vmovsd	%xmm5, (%rax)

.Lrow_done:
	decq	%r11
	jnz	.Lcol

.Ldone:
	ret

	.size	combo_matvec, .-combo_matvec
	.section	.note.GNU-stack,"",@progbits
