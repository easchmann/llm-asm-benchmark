# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp,
#                 r8=x, r9=y
# GNU assembler, AT&T syntax. AVX + FMA. No AVX-512. No calls.
# Fused single pass per row: accA = A[i,:] . x, accB = B[i,:] . x,
# then y[i] = alpha*accA + beta*accB. tmp is never touched (allowed:
# scratch only, final contents unchecked, y independent of it).
#
# NOTE on AT&T FMA operand order: AT&T reverses Intel's operands, so
#   vfmadd231pd %ymm4, %ymm5, %ymm2
# means (Intel) vfmadd231pd ymm2, ymm5, ymm4 -> ymm2 = ymm2*ymm5 + ymm4.

	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp			# restore 16-byte rsp alignment

	# ---------- one-time setup ----------
	mov	%rdi, %r12			# r12 = n
	mov	%rdi, %rcx
	shl	$3, %rcx			# rcx = 8*n = row stride in bytes
	mov	%rsi, %r13			# r13 = running A row pointer
	mov	%rdx, %r14			# r14 = running B row pointer
	mov	%r8,  %r15			# r15 = x base pointer
	mov	%rdi, %r11
	and	$-4, %r11			# r11 = n & ~3 (vector limit in elements)
	vmovapd	%xmm0, %xmm8			# xmm8 = alpha
	vmovapd	%xmm1, %xmm9			# xmm9 = beta
	xor	%ebx, %ebx			# rbx = i (row index)

	# ---------- outer row loop ----------
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2		# vector accumulator for A-row dot
	vxorpd	%ymm3, %ymm3, %ymm3		# vector accumulator for B-row dot
	vxorpd	%xmm0, %xmm0, %xmm0		# scalar tail accumulator (A)
	vxorpd	%xmm1, %xmm1, %xmm1		# scalar tail accumulator (B)
	mov	%r15, %rax			# rax = running x pointer
	xor	%r10d, %r10d			# r10 = j (column index)

	# vector loop: 4 doubles per iteration, while j < n & ~3
.Lvec_loop:
	cmp	%r11, %r10
	jae	.Ltail_loop
	vmovupd	(%rax), %ymm4			# x[j..j+3]
	vmovupd	(%r13), %ymm5			# A[i][j..j+3]
	vmovupd	(%r14), %ymm6			# B[i][j..j+3]
	vfmadd231pd %ymm4, %ymm5, %ymm2		# accA += Arow * xvec
	vfmadd231pd %ymm4, %ymm6, %ymm3		# accB += Brow * xvec
	add	$32, %rax
	add	$32, %r13
	add	$32, %r14
	add	$4, %r10
	jmp	.Lvec_loop

	# scalar tail: remaining 0..3 elements
.Ltail_loop:
	cmp	%r12, %r10
	jae	.Lreduce
	vmovsd	(%rax), %xmm4			# x[j]
	vmovsd	(%r13), %xmm5			# A[i][j]
	vmovsd	(%r14), %xmm6			# B[i][j]
	vfmadd231sd %xmm4, %xmm5, %xmm0		# accA_t += A[i][j]*x[j]
	vfmadd231sd %xmm4, %xmm6, %xmm1		# accB_t += B[i][j]*x[j]
	add	$8, %rax
	add	$8, %r13
	add	$8, %r14
	add	$1, %r10
	jmp	.Ltail_loop

	# reduce the 4 lanes of each vector accumulator, fold in tail sums.
	# Careful: vhaddpd with dst == both srcs would compute 2*(a0+a1) in
	# lane0 (its high 128-bit lane repeats the LOW lane's result), so the
	# full sum would be wrong.  Instead: add high 128-bit lane into low,
	# then one in-lane horizontal add gives the total sum in lane0.
.Lreduce:
	vextractf128 $1, %ymm2, %xmm5		# xmm5 = [a2, a3]
	vaddpd	%xmm5, %xmm2, %xmm2		# xmm2 = [a0+a2, a1+a3]
	vhaddpd	%xmm2, %xmm2, %xmm2		# xmm2[63:0] = a0+a1+a2+a3 (dotA)
	vextractf128 $1, %ymm3, %xmm4		# same reduction for accB
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3		# xmm3[63:0] = dotB
	vaddsd	%xmm0, %xmm2, %xmm2		# dotA += scalar tail (A)
	vaddsd	%xmm1, %xmm3, %xmm3		# dotB += scalar tail (B)

	# y[i] = alpha*dotA + beta*dotB
	vmulsd	%xmm3, %xmm9, %xmm5		# xmm5 = beta * dotB
	vmulsd	%xmm2, %xmm8, %xmm6		# xmm6 = alpha * dotA
	vaddsd	%xmm6, %xmm5, %xmm5		# xmm5 = alpha*dotA + beta*dotB
	vmovsd	%xmm5, (%r9)			# y[i] = result

	# advance to next row
	add	%rcx, %r13			# A row pointer += 8*n
	add	%rcx, %r14			# B row pointer += 8*n
	add	$8, %r9				# next y element
	add	$1, %rbx
	cmp	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	gesummv, .-gesummv
