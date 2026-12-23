	.text
	.globl	atax
	.type	atax, @function
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
# System V AMD64:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Only caller-saved registers are used, so the stack is never touched.
#
atax:
	# r11 = vector end = n & ~3 (largest multiple of 4 <= n)
	movq	%rsi, %r11
	andq	$-4, %r11

	# ---------------- first loop: y[j] = 0.0 ----------------
	xorl	%r10d, %r10d
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmpq	%r11, %r10
	jge	.Lzero_tail
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rsi, %r10
	jge	.Lrows
	vmovsd	%xmm0, (%r8,%r10,8)		# 8-byte store only
	addq	$1, %r10
	jmp	.Lzero_tail

	# ---------------- row loop over i ----------------
.Lrows:
	testq	%rdi, %rdi
	jle	.Ldone
.Lrow:
	# ---- tmp[i] = sum_j A[i][j] * x[j] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# 4 partial sums
	xorl	%r10d, %r10d
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_sum
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_sum:
	# horizontal reduction of the four lanes of ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0	# two partial sums
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0	# scalar sum in xmm0[0]
.Ldot_tail:
	cmpq	%rsi, %r10
	jge	.Ldot_store
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_tail
.Ldot_store:
	vmovsd	%xmm0, (%r9)			# tmp[i] = s

	# ---- y[j] += A[i][j] * tmp[i] ----
	vbroadcastsd	(%r9), %ymm1		# s in all four lanes
	xorl	%r10d, %r10d
.Lacc_vec:
	cmpq	%r11, %r10
	jge	.Lacc_tail
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lacc_vec
.Lacc_tail:
	cmpq	%rsi, %r10
	jge	.Lrow_next
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2		# xmm1[0] = s
	vaddsd	(%r8,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lacc_tail

.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx		# advance to next row of A
	addq	$8, %r9				# next tmp element
	decq	%rdi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
