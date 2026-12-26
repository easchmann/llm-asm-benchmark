	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI argument locations:
#   n     = rdi
#   alpha = xmm0
#   beta  = xmm1
#   A     = rsi
#   B     = rdx
#   tmp   = rcx
#   x     = r8
#   y     = r9
#
# All registers used are caller-saved; this is a leaf function,
# so there is no prologue and no stack frame.
#
# Register roles inside the body:
#   rdi = n (unchanged)
#   rsi = pointer to current row of A (advanced by 8*n per row)
#   rdx = pointer to current row of B (advanced by 8*n per row)
#   rcx = pointer to tmp[i]   (advanced by 8 per row)
#   r8  = base of x (unchanged)
#   r9  = pointer to y[i]     (advanced by 8 per row)
#   r10 = i (outer loop counter)
#   r11 = j (inner loop counter)
#   rax = nvec = n rounded down to a multiple of 4
#   ymm2 = 4-lane accumulator for sum A[i][j]*x[j]
#   ymm3 = 4-lane accumulator for sum B[i][j]*x[j]
#   ymm4/xmm4 = loaded x values / scalar x[j]
#   ymm5/xmm5, xmm6, xmm7 = scratch

gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = nvec = n & -4 (multiple of 4 <= n)

	xorl	%r10d, %r10d		# i = 0

.Louter:
	cmpq	%rdi, %r10		# while (i < n)
	jge	.Ldone

	# --- zero the two row accumulators ---
	vxorpd	%ymm2, %ymm2, %ymm2	# sA lanes = 0
	vxorpd	%ymm3, %ymm3, %ymm3	# sB lanes = 0

	xorl	%r11d, %r11d		# j = 0

	# --- vector loop: 4 doubles per iteration, while j < nvec ---
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]

	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# sA += A[i][j..]*x[j..]

	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3	# sB += B[i][j..]*x[j..]

	addq	$4, %r11
	jmp	.Lvec

	# --- horizontal reduction of both accumulators ---
.Lreduce:
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2	# low+high 128-bit halves
	vunpckhpd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# xmm2[0] = full row sum of A part

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	# xmm3[0] = full row sum of B part

	# --- scalar tail loop: remaining n mod 4 columns, while j < n ---
.Ltail:
	cmpq	%rdi, %r11
	jge	.Lcombine

	vmovsd	(%r8,%r11,8), %xmm4	# x[j]

	vmovsd	(%rsi,%r11,8), %xmm5	# A[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# sA += A[i][j]*x[j]

	vmovsd	(%rdx,%r11,8), %xmm5	# B[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	# sB += B[i][j]*x[j]

	incq	%r11
	jmp	.Ltail

	# --- per-row epilogue: tmp[i] = sA; y[i] = alpha*sA + beta*sB ---
.Lcombine:
	vmovsd	%xmm2, (%rcx)		# tmp[i] = sA
	vmulsd	%xmm0, %xmm2, %xmm6	# alpha * sA
	vmulsd	%xmm1, %xmm3, %xmm7	# beta * sB
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9)		# y[i] = alpha*sA + beta*sB

	# --- advance row/element pointers ---
	leaq	(%rsi,%rdi,8), %rsi	# A row pointer += 8*n bytes
	leaq	(%rdx,%rdi,8), %rdx	# B row pointer += 8*n bytes
	addq	$8, %rcx		# &tmp[i+1]
	addq	$8, %r9			# &y[i+1]

	incq	%r10
	jmp	.Louter

.Ldone:
	vzeroupper			# avoid AVX->SSE transition penalty
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
