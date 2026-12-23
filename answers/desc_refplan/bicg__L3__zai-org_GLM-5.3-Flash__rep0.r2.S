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
	movq	8(%rsp), %r10		# r10 = r

	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = zero

	# ------------------------------------------------------------
	# Clear s[0 .. m-1]  (contents undefined on entry)
	# ------------------------------------------------------------
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4
	xorl	%eax, %eax		# j = 0
.Lclear_vec:
	cmpq	%r11, %rax
	jae	.Lclear_tail
	vmovups	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_tail:
	movq	%r11, %rax
.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lcleared
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar
.Lcleared:

	# ------------------------------------------------------------
	# Main loop over rows i = 0 .. n-1
	# ------------------------------------------------------------
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = row*p accumulator
	vbroadcastsd	(%r10), %ymm3	# ymm3 = r[i] (double broadcast to all lanes)

	# ---- vector part: j = 0 .. (m & -4) - 1, step 4 ----
	movq	%rdi, %r11
	andq	$-4, %r11
	xorl	%eax, %eax
.Lvec_loop:
	cmpq	%r11, %rax
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4		# ymm4 = A[i][j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm5		# ymm5 = A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5	# + s[j..j+3]
	vmovupd	%ymm5, (%rcx,%rax,8)		# s[j..j+3] = result
	vmulpd	(%r9,%rax,8), %ymm4, %ymm4	# ymm4 = A * p[j..j+3]
	vaddpd	%ymm4, %ymm2, %ymm2		# accumulate row*p
	addq	$4, %rax
	jmp	.Lvec_loop

	# ---- reduce ymm2 (4 lanes) to a scalar sum in xmm2 ----
.Lreduce:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 low 64 bits = sum

	# ---- scalar part: j = (m & -4) .. m-1 ----
	movq	%r11, %rax
.Lscalar_loop:
	cmpq	%rdi, %rax
	jae	.Lrow_done
	vmovsd	(%rdx,%rax,8), %xmm4		# xmm4 = A[i][j]
	vmulsd	%xmm3, %xmm4, %xmm5		# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)		# s[j] += A[i][j]*r[i]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm4	# A[i][j] * p[j]
	vaddsd	%xmm4, %xmm2, %xmm2		# accumulate sum
	incq	%rax
	jmp	.Lscalar_loop

	# ---- store q[i], advance pointers, next row ----
.Lrow_done:
	vmovsd	%xmm2, (%r8)			# q[i] = sum
	movq	%rdi, %r11
	shlq	$3, %r11			# 8*m bytes per row
	addq	%r11, %rdx			# next row of A
	addq	$8, %r10			# next r[i]
	addq	$8, %r8				# next q[i]
	decq	%rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, . - bicg
