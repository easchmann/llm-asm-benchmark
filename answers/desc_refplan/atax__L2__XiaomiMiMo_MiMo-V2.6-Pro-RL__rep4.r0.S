	.text
	.globl	atax
	.type	atax, @function
atax:
	# System V arguments:
	#   rdi = m          (rows remaining)
	#   rsi = n          (columns)
	#   rdx = A          (row pointer, advances by 8*n per row)
	#   rcx = x
	#   r8  = y          (output)
	#   r9  = tmp        (foreign scratch, advances by 8 per row)
	#   r10 = column index j
	#   r11 = n & ~3     (end of the 4-wide vector parts)
	#
	# Only caller-saved registers are used, so nothing is pushed and the
	# stack is never touched.

	mov	%rsi, %r11
	and	$-4, %r11		# r11 = n & -4  (last 4-element index)

	# ---------------------------------------------------------------
	# 1) y := 0   (its incoming contents are undefined)
	# ---------------------------------------------------------------
	vxorps	%ymm0, %ymm0, %ymm0	# all-zero vector (and zero xmm0)

	xor	%r10, %r10		# j = 0
.Lclr_vec:
	cmp	%r11, %r10
	jge	.Lclr_sca
	vmovupd	%ymm0, (%r8, %r10, 8)	# y[j..j+3] = 0
	add	$4, %r10
	jmp	.Lclr_vec

.Lclr_sca:
	cmp	%rsi, %r10
	jge	.Lrows
	vmovsd	%xmm0, (%r8, %r10, 8)	# y[j] = 0
	inc	%r10
	jmp	.Lclr_sca

	# ---------------------------------------------------------------
	# 2) For every row i of A:
	#       s        = dot(A[i], x)      -> tmp[i]
	#       y[j]    += A[i][j] * s        for all j
	# ---------------------------------------------------------------
.Lrows:
	test	%rdi, %rdi
	jle	.Ldone			# defensive: m >= 1 is guaranteed

.Lrow:
	# ---- 2a) s = A[i] . x ---------------------------------------
	vxorpd	%ymm1, %ymm1, %ymm1	# 4 partial sums
	xor	%r10, %r10

.Ldot_vec:
	cmp	%r11, %r10
	jge	.Ldot_hsum
	vmovupd	(%rdx, %r10, 8), %ymm2		# A[i][j..j+3]
	vmovupd	(%rcx, %r10, 8), %ymm3		# x[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %r10
	jmp	.Ldot_vec

.Ldot_hsum:
	vextractf128 $1, %ymm1, %xmm2		# xmm2 = lanes 2,3
	vaddpd	%xmm2, %xmm1, %xmm1		# xmm1 = [a0+a2, a1+a3, ..]
	vmovhlps %xmm1, %xmm1, %xmm2		# xmm2 = a1+a3
	vaddsd	%xmm2, %xmm1, %xmm1		# xmm1 = sum of the 4 lanes

.Ldot_sca:				# tail columns j < n
	cmp	%rsi, %r10
	jge	.Ldot_store
	vmovsd	(%rdx, %r10, 8), %xmm2
	vmulsd	(%rcx, %r10, 8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%r10
	jmp	.Ldot_sca

.Ldot_store:
	vmovsd	%xmm1, (%r9)		# tmp[i] = s

	# ---- 2b) y += A[i] * s -------------------------------------
	vbroadcastsd (%r9), %ymm4	# s duplicated in 4 lanes
	xor	%r10, %r10

.Laxpy_vec:
	cmp	%r11, %r10
	jge	.Laxpy_sca
	vmovupd	(%rdx, %r10, 8), %ymm2		# A[i][j..j+3]
	vmulpd	%ymm4, %ymm2, %ymm2		# * s
	vmovupd	(%r8, %r10, 8), %ymm5		# y[j..j+3]
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, (%r8, %r10, 8)
	add	$4, %r10
	jmp	.Laxpy_vec

.Laxpy_sca:				# tail columns j < n
	cmp	%rsi, %r10
	jge	.Lnext
	vmovsd	(%rdx, %r10, 8), %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2		# * s
	vaddsd	(%r8, %r10, 8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8, %r10, 8)
	inc	%r10
	jmp	.Laxpy_sca

.Lnext:
	lea	(%rdx, %rsi, 8), %rdx	# advance A to the next row
	add	$8, %r9			# advance tmp to tmp[i+1]
	dec	%rdi
	jg	.Lrow

	# ---------------------------------------------------------------
	# 3) Clean up and return
	# ---------------------------------------------------------------
.Ldone:
	vzeroupper
	ret

	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
