	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use inside:
#   rdx = pointer to current row of A (advances by 8*n per row)
#   r9  = pointer to tmp[i]        (advances by 8 per row)
#   rdi = remaining row count      (counts down to 0)
#   r10 = column index j
#   r11 = n & -4  (end of the 4-wide vector part)
#   ymm0 = dot-product accumulator / zero vector
#   ymm1 = load/multiply scratch
#   ymm2 = broadcast of tmp[i]

atax:
	# r11 = n rounded down to a multiple of 4
	movq	%rsi, %r11
	andq	$-4, %r11

	# ---- clear y[0..n-1] ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_loop
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar

	# ---- row loop: for i = 0 .. m-1 ----
.Lrow_loop:
	# dot product s = sum_j A[i][j] * x[j], four lanes in ymm0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	# fold the four lanes of ymm0 into one scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i] = s
	vbroadcastsd	(%r9), %ymm2	# ymm2 = s in all four lanes

	# y[j] += A[i][j] * s for all j
	xorl	%r10d, %r10d
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%r8,%r10,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_next
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx	# next row of A
	addq	$8, %r9			# next tmp slot
	subq	$1, %rdi
	jg	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
