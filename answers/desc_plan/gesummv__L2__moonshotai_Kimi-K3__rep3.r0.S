# gesummv — y = alpha*A*x + beta*B*x
# x86-64, GNU as, AT&T syntax, System V AMD64 ABI
#
# Arguments:
#   rdi  = n        (long)
#   rsi  = A        (const double *, n x n row-major)
#   rdx  = B        (const double *, n x n row-major)
#   rcx  = tmp      (double *, unused scratch)
#   r8   = x        (const double *)
#   r9   = y        (double *)
#   xmm0 = alpha
#   xmm1 = beta
#
# Register use inside the function:
#   rdi  = n (unchanged)             rsi  = A base (unchanged)
#   rdx  = B base (unchanged)        r8   = x base (unchanged)
#   r9   = y base (unchanged)        rcx  = row byte stride = 8*n
#   r12  = n & -4 (vector bound)     rbx  = current B row pointer
#   r10  = i (row index)             r11  = j (column index)
#   rax  = current A row pointer
#   xmm0 = alpha, xmm1 = beta (loop-invariant)
#   ymm2/ymm3 = A/B dot-product accumulators
#   ymm4 = current 4 x values, ymm5 = product temp, xmm6 = reduction temp

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	%rbx
	push	%r12

	lea	(%rdi,%rdi,1), %rcx
	lea	(%rcx,%rcx,2), %rcx
	lea	(%rcx,%rcx,1), %rcx		# rcx = 8*n (row byte stride)
	mov	%rdi, %r12
	and	$-4, %r12			# r12 = largest multiple of 4 <= n

	mov	%rsi, %rax			# rax = &A[0][0]
	mov	%rdx, %rbx			# rbx = &B[0][0]
	xor	%r10d, %r10d			# i = 0

.Lrow:
	# ---- start row i: zero both accumulators, j = 0 ----
	vxorpd	%ymm2, %ymm2, %ymm2		# dotA (vector)
	vxorpd	%ymm3, %ymm3, %ymm3		# dotB (vector)
	xor	%r11d, %r11d			# j = 0

	# ---- vector inner loop: 4 columns per iteration ----
.Lvec:
	cmp	%r12, %r11
	jae	.Lreduce
	vmovupd	(%r8,%r11,8), %ymm4		# x[j..j+3]
	vmulpd	(%rax,%r11,8), %ymm4, %ymm5	# A[i][j..j+3] * x[...]
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rbx,%r11,8), %ymm4, %ymm5	# B[i][j..j+3] * x[...]
	vaddpd	%ymm5, %ymm3, %ymm3
	add	$4, %r11
	jmp	.Lvec

	# ---- horizontal reductions (pure AVX) ----
.Lreduce:
	vextractf128 $1, %ymm2, %xmm6		# dotA: fold high 128 into low
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2		# sum in low double of xmm2

	vextractf128 $1, %ymm3, %xmm6		# dotB: fold high 128 into low
	vaddpd	%xmm6, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3		# sum in low double of xmm3

	# ---- scalar tail: remaining n mod 4 columns ----
.Ltail:
	cmp	%rdi, %r11
	jae	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4		# x[j]
	vmulsd	(%rax,%r11,8), %xmm4, %xmm5	# A[i][j]*x[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rbx,%r11,8), %xmm4, %xmm5	# B[i][j]*x[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	inc	%r11
	jmp	.Ltail

	# ---- y[i] = alpha*dotA + beta*dotB ----
.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * dotA
	vmulsd	%xmm1, %xmm3, %xmm3		# beta * dotB
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)		# store y[i]

	# ---- advance to next row ----
	add	%rcx, %rax			# A row pointer += 8*n
	add	%rcx, %rbx			# B row pointer += 8*n
	inc	%r10
	cmp	%rdi, %r10
	jb	.Lrow

	vzeroupper
	pop	%r12
	pop	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
