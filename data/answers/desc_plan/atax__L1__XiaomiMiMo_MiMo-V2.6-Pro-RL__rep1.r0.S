	.text
	.globl	atax
	.type	atax,@function
atax:
	#--------------------------------------------------------------
	# System V AMD64:  rdi = m, rsi = n, rdx = A,
	#                  rcx = x, r8 = y, r9 = tmp
	#
	# rdi  = rows left (counted down)
	# rsi  = n                       (never changed)
	# rdx  = pointer to current row of A  (advanced by 8*n per row)
	# rcx  = base of x               (never changed)
	# r8   = base of y               (never changed)
	# r9   = pointer to tmp[i]       (advanced by 8 per row)
	# rax  = column index j
	# r10  = n4 = n & ~3             (end of every vector body)
	# xmm0 = scalar dot-product accumulator s
	# ymm6 = +0.0 constant,  xmm7 = scratch
	# Only caller-saved registers are used -> no prologue/epilogue
	# beyond vzeroupper + ret, no stack use.
	#--------------------------------------------------------------

	movq	%rsi, %r10
	andq	$-4, %r10		# r10 = n4 = n & ~3
	vxorpd	%ymm6, %ymm6, %ymm6	# ymm6 = +0.0 (all lanes)

	#--------------------------------------------------------------
	# Loop 0: y[0 .. n-1] = 0
	#--------------------------------------------------------------
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jae	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm6, (%r8,%rax,8)	# 4 doubles at a time
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lzero_vec
.Lzero_tail:
	cmpq	%rsi, %rax
	jae	.Lrow_start
.Lzero_scalar:
	vmovsd	%xmm6, (%r8,%rax,8)	# exactly one double, never overruns
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	.Lzero_scalar

.Lrow_start:
	testq	%rdi, %rdi
	jz	.Ldone

	#--------------------------------------------------------------
	# Row loop over i = 0 .. m-1
	#--------------------------------------------------------------
.Lrow_loop:

	#--------------------------------------------------------------
	# Pass A:  tmp[i] = sum_j A[i][j] * x[j]
	#
	# Loads and multiplies are 4-wide (each vmulpd lane is exactly
	# the same IEEE double multiply as the scalar form), but the
	# four products are folded into the running sum strictly one
	# after another in increasing j order, so the value of s is
	# bit-identical to the plain scalar left-to-right loop.
	#--------------------------------------------------------------
	vxorpd	%xmm0, %xmm0, %xmm0	# s = +0.0
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jae	.Lpa_tail
.Lpa_vec:
	vmovupd	(%rdx,%rax,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm2	# x[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm3	# p0,p1,p2,p3

	vaddsd	%xmm3, %xmm0, %xmm0	# s += p0  (low lane, low 128)
	vunpckhpd %xmm3, %xmm3, %xmm7	# xmm7[0] = p1
	vaddsd	%xmm7, %xmm0, %xmm0	# s += p1
	vextractf128 $1, %ymm3, %xmm7	# xmm7[0] = p2, xmm7[1] = p3
	vaddsd	%xmm7, %xmm0, %xmm0	# s += p2
	vunpckhpd %xmm7, %xmm7, %xmm7	# xmm7[0] = p3
	vaddsd	%xmm7, %xmm0, %xmm0	# s += p3

	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lpa_vec

.Lpa_tail:				# 0..3 remaining elements
	cmpq	%rsi, %rax
	jae	.Lpa_done
.Lpa_scalar:
	vmovsd	(%rdx,%rax,8), %xmm1		# A[i][j]
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1	# A[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0		# s += product
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	.Lpa_scalar
.Lpa_done:
	vmovsd	%xmm0, (%r9)			# tmp[i] = s

	#--------------------------------------------------------------
	# Pass B:  y[j] += A[i][j] * tmp[i]
	# Elementwise, separate multiply and add (no FMA) -> bit-exact.
	#--------------------------------------------------------------
	vbroadcastsd (%r9), %ymm5	# t broadcast to 4 lanes
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jae	.Lpb_tail
.Lpb_vec:
	vmovupd	(%rdx,%rax,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%r8,%rax,8), %ymm4	# y[j..j+3]
	vmulpd	%ymm5, %ymm1, %ymm3	# product
	vaddpd	%ymm3, %ymm4, %ymm4	# y + product
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lpb_vec
.Lpb_tail:
	cmpq	%rsi, %rax
	jae	.Lpb_done
.Lpb_scalar:
	vmovsd	(%rdx,%rax,8), %xmm1		# A[i][j]
	vmulsd	%xmm5, %xmm1, %xmm1		# * tmp[i]
	vaddsd	(%r8,%rax,8), %xmm1, %xmm1	# y[j] + product
	vmovsd	%xmm1, (%r8,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	.Lpb_scalar
.Lpb_done:

	# next row: A += 8*n, tmp += 8, rows left--
	leaq	(%rdx,%rsi,8), %rdx
	addq	$8, %r9
	subq	$1, %rdi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
