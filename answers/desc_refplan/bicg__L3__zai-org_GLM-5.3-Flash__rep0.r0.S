# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s = A^T * r   (clear s, then for each row i: s[j] += A[i][j]*r[i])
# q = A * p     (q[i] = sum_j A[i][j]*p[j])
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX (256-bit), no AVX-512, no calls.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# r (7th arg) is on the stack at 8(%rsp)
	mov	r10, [rsp + 8]		# r10 = r

	vxorps	ymm0, ymm0, ymm0	# ymm0 = zero

	# ------------------------------------------------------------
	# Clear s[0 .. m-1]  (contents undefined on entry)
	# ------------------------------------------------------------
	mov	r11, rdi
	and	r11, -4			# r11 = m & -4
	xor	eax, eax		# j = 0
.Lclear_vec:
	cmp	rax, r11
	jae	.Lclear_tail
	vmovups	[rcx + rax*8], ymm0
	add	rax, 4
	jmp	.Lclear_vec
.Lclear_tail:
	mov	rax, r11
.Lclear_scalar:
	cmp	rax, rdi
	jae	.Lcleared
	vmovsd	[rcx + rax*8], xmm0
	inc	rax
	jmp	.Lclear_scalar
.Lcleared:

	# ------------------------------------------------------------
	# Main loop over rows i = 0 .. n-1
	# ------------------------------------------------------------
.Lrow_loop:
	vxorps	ymm2, ymm2, ymm2	# ymm2 = row*p accumulator
	vbroadcastss	ymm3, [r10]	# ymm3 = r[i]

	# ---- vector part: j = 0 .. (m & -4) - 1, step 4 ----
	mov	r11, rdi
	and	r11, -4
	xor	eax, eax
.Lvec_loop:
	cmp	rax, r11
	jae	.Lreduce
	vmovups	ymm4, [rdx + rax*8]		# ymm4 = A[i][j..j+3]
	vmulps	ymm5, ymm4, ymm3		# ymm5 = A * r[i]
	vaddps	ymm5, ymm5, [rcx + rax*8]	# + s[j..j+3]
	vmovups	[rcx + rax*8], ymm5		# s[j..j+3] = result
	vmulps	ymm4, ymm4, [r9 + rax*8]	# ymm4 = A * p[j..j+3]
	vaddps	ymm2, ymm2, ymm4		# accumulate row*p
	add	rax, 4
	jmp	.Lvec_loop

	# ---- reduce ymm2 (8 lanes) to a scalar sum in xmm2 ----
.Lreduce:
	vextractf128	xmm4, ymm2, 1
	vaddps	xmm2, xmm2, xmm4
	vpermilpd	xmm4, xmm2, 1
	vaddsd	xmm2, xmm2, xmm4	# xmm2 low 64 bits = sum

	# ---- scalar part: j = (m & -4) .. m-1 ----
	mov	rax, r11
.Lscalar_loop:
	cmp	rax, rdi
	jae	.Lrow_done
	vmovsd	xmm4, [rdx + rax*8]		# xmm4 = A[i][j]
	vmulsd	xmm5, xmm4, xmm3		# A[i][j] * r[i]
	vaddsd	xmm5, xmm5, [rcx + rax*8]
	vmovsd	[rcx + rax*8], xmm5		# s[j] += A[i][j]*r[i]
	vmulsd	xmm4, xmm4, [r9 + rax*8]	# A[i][j] * p[j]
	vaddsd	xmm2, xmm2, xmm4		# accumulate sum
	inc	rax
	jmp	.Lscalar_loop

	# ---- store q[i], advance pointers, next row ----
.Lrow_done:
	vmovsd	[r8], xmm2			# q[i] = sum
	mov	r11, rdi
	shl	r11, 3				# 8*m bytes per row
	add	rdx, r11			# next row of A
	add	r10, 8				# next r[i]
	add	r8, 8				# next q[i]
	dec	rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, . - bicg
