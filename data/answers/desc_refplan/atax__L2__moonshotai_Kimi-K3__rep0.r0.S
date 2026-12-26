	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Computes y = A^T (A x).  A is m x n, row-major.
#
# Register use:
#   rdi = m            (remaining row count, decremented to 0)
#   rsi = n
#   rdx = A            (pointer to current row, advances by 8*n per row)
#   rcx = x
#   r8  = y
#   r9  = tmp          (pointer to tmp[i], advances by 8 per row)
#   r10 = j            (column index)
#   r11 = n & -4       (end of the 4-wide vector part)
#   ymm0 = dot-product accumulator
#   ymm1 = broadcast of s = tmp[i] / scratch
#   ymm2, ymm3 = scratch for the y update
#   ymm4 = zero vector for clearing y
#
# Only caller-saved registers are used; nothing is saved or pushed.

atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n rounded down to multiple of 4

	# ---- Clear y (initial contents undefined): y[0..n-1] = 0 ----
	vxorpd	%ymm4, %ymm4, %ymm4
	xorq	%r10, %r10
.Lclr_vec:
	cmpq	%r11, %r10
	jge	.Lclr_scalar
	vmovupd	%ymm4, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclr_vec
.Lclr_scalar:
	cmpq	%rsi, %r10
	jge	.Lclr_done
	vmovsd	%xmm4, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclr_scalar
.Lclr_done:

	# ---- Row loop: while (rdi > 0) ----
.Lrow_test:
	testq	%rdi, %rdi
	jle	.Lreturn

	# ---- (a) s = dot(A[i][0..n-1], x[0..n-1]) ----
	vxorpd	%ymm0, %ymm0, %ymm0	# 4 partial sums
	xorq	%r10, %r10
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	# fold 4 lanes into the low scalar of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes: [lo0+hi0, lo1+hi1]
	vpermilpd	$1, %xmm0, %xmm1	# swap the two lanes
	vaddsd	%xmm1, %xmm0, %xmm0	# low lane = total so far
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:

	# ---- (b) tmp[i] = s ----
	vmovsd	%xmm0, (%r9)

	# ---- (c) y[j] += s * A[i][j] for all j ----
	vbroadcastsd	%xmm0, %ymm1	# all 4 lanes = s
	xorq	%r10, %r10
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2	# s * A[i][j..j+3]
	vmovupd	(%r8,%r10,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	# low lane of xmm1 is s
	vmovsd	(%r8,%r10,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lupd_done:

	# ---- (d) advance to next row ----
	leaq	(%rdx,%rsi,8), %rdx	# rdx += 8*n (next row of A)
	addq	$8, %r9			# r9  -> tmp[i+1]
	decq	%rdi
	jmp	.Lrow_test

.Lreturn:
	vzeroupper
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
