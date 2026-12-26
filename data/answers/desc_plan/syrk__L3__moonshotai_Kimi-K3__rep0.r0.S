# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# C[i][j] = alpha * dot(A row i, A row j) + beta * C[i][j],  for 0 <= j <= i < n.
# Only the lower triangle of C (diagonal included) is touched.
#
# System V AMD64:  n = rdi, m = rsi, alpha = xmm0, beta = xmm1, C = rdx, A = rcx.
# Leaf function: uses no callee-saved registers, calls nothing, and keeps one
# constant (vec_bytes) in the 128-byte red zone at -8(%rsp).
# ISA: AVX only (no FMA, no AVX-512).

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# ---- one-time setup -------------------------------------------------
	mov	%rdx, %r9		# r9  = &C[0][0] (later: &C[i][0])
	shl	$3, %rdi		# rdi = 8*n  = C row stride (bytes)
	shl	$3, %rsi		# rsi = 8*m  = A row stride = k-loop byte bound
	mov	%rdi, %rax
	shr	$3, %rax		# rax = n
	imul	%rdi, %rax		# rax = 8*n*n
	add	%r9, %rax		# rax = C_end = C + 8*n*n (outer loop limit)
	mov	%rsi, %rdx
	and	$-32, %rdx		# rdx = 8*(m & ~3) = 32*floor(m/4)
	mov	%rdx, -8(%rsp)		# vec_bytes, red-zone constant
	mov	%rcx, %r8		# r8  = &A[0][0] (later: &A[i][0])
	# rcx stays = A base (reset source for the A row-j pointer)
	# xmm0 = alpha, xmm1 = beta: preserved for the whole function

	# ---- outer loop over rows i (runs exactly n times, n >= 1) ---------
.Lrow:
	mov	%r9, %r10		# r10 = &C[i][0]  (advances by 8 per j)
	mov	%rcx, %r11		# r11 = &A[0][0]  (advances by 8m per j)

	# ---- inner loop over j = 0..i (stops after r11 == r8, i.e. j == i) --
.Lcol:
	# dot product:  dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
	vxorpd	%ymm4, %ymm4, %ymm4	# vector accumulator
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar tail accumulator
	xor	%edx, %edx		# rdx = k byte offset
	cmp	-8(%rsp), %rdx		# enter vector loop only if vec_bytes > 0
	jae	.Ltail_test
.Lvec:					# 4 doubles per iteration
	vmovupd	(%r8,%rdx), %ymm5
	vmulpd	(%r11,%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	add	$32, %rdx
	cmp	-8(%rsp), %rdx
	jb	.Lvec
.Ltail_test:
	cmp	%rsi, %rdx		# tail runs m mod 4 times (0 if m%4==0)
	jae	.Lreduce
.Ltail:					# 1 double per iteration
	vmovsd	(%r8,%rdx), %xmm5
	vmulsd	(%r11,%rdx), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm6, %xmm6
	add	$8, %rdx
	cmp	%rsi, %rdx
	jb	.Ltail
.Lreduce:
	# horizontal sum of ymm4, then add the scalar tail
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4	# lanes: d0+d2, d1+d3
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 = dot vector part
	vaddsd	%xmm6, %xmm4, %xmm4	# xmm4 = full dot product

	# C[i][j] = alpha*dot + beta*C[i][j]
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * dot
	vmovsd	(%r10), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * C[i][j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r10)

	add	$8, %r10		# next C[i][j+1]
	cmp	%r8, %r11		# was this j == i ?
	je	.Lrow_next
	add	%rsi, %r11		# next A row j
	jmp	.Lcol

.Lrow_next:
	add	%rsi, %r8		# r8 = &A[i+1][0]
	add	%rdi, %r9		# r9 = &C[i+1][0]
	cmp	%rax, %r9		# more rows while r9 < C_end
	jb	.Lrow

	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
