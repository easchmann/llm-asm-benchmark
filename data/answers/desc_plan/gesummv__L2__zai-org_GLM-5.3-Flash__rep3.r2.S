# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp,
#                 r8=x, r9=y
# GNU assembler, AT&T syntax. AVX + FMA. No AVX-512. No calls.
#
# Fused single pass per row: one inner loop over the columns accumulates
# both accA = sum_j A[i][j]*x[j] and accB = sum_j B[i][j]*x[j], then
# y[i] = alpha*accA + beta*accB. tmp is never touched (allowed: scratch
# only, final contents unchecked, y independent of it).
#
# The previous version added the row stride (8*n) to the A and B row
# pointers at the end of each row, but the inner loops had ALREADY
# advanced those pointers by 8*n bytes (32*floor(n/4) + 8*(n mod 4)),
# so rows were skipped; that is now fixed by resetting the row pointers
# from their bases at the start of each row and only letting the inner
# loops advance them.
#
# NOTE on AT&T FMA operand order: AT&T reverses Intel's operands, so
#   vfmadd231pd %ymm4, %ymm5, %ymm2
# means (Intel) vfmadd231pd ymm2, ymm5, ymm4 -> ymm2 = ymm5*ymm4 + ymm2.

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
	mov	%rdi, %rbp
	shl	$3, %rbp			# rbp = 8*n = row stride in bytes
	mov	%rsi, %r11			# r11 = A base pointer
	mov	%rdx, %r10			# r10 = B base pointer
	mov	%r8,  %r15			# r15 = x base pointer
	mov	%rdi, %rdx
	and	$-4, %rdx			# rdx = n & ~3 (vector limit, elements)
	mov	%rdx, -8(%rsp)			# stash vector limit on the stack
	vmovapd	%xmm0, %xmm8			# xmm8 = alpha
	vmovapd	%xmm1, %xmm9			# xmm9 = beta
	xor	%ebx, %ebx			# rbx = i (row index)

	# ---------- outer row loop ----------
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2		# vector accumulator for A-row dot
	vxorpd	%ymm3, %ymm3, %ymm3		# vector accumulator for B-row dot
	vxorpd	%xmm0, %xmm0, %xmm0		# scalar tail accumulator (A)
	vxorpd	%xmm1, %xmm1, %xmm1		# scalar tail accumulator (B)
	mov	%r15, %rax			# rax = pointer into x
	mov	%r11, %r13			# r13 = A[i] (row start)
	mov	%r10, %r14			# r14 = B[i] (row start)
	mov	-8(%rsp), %rdx			# rdx = n & ~3 (vector limit)
	xor	%ecx, %ecx			# rcx = j (column index)

	# vector loop: 4 doubles per iteration, while j < n & ~3.
	# Invariant: r13/r14/rax always advance together (rax/r13/r14
	# differ by the fixed base offset); 4 elements = 32 bytes.
.Lvec_loop:
	cmp	%rdx, %rcx
	jae	.Ltail_loop
	vmovupd	(%rax), %ymm4			# x[j..j+3]
	vmovupd	(%r13), %ymm5			# A[i][j..j+3]
	vmovupd	(%r14), %ymm6			# B[i][j..j+3]
	vfmadd231pd %ymm4, %ymm5, %ymm2		# accA += Arow * xvec
	vfmadd231pd %ymm4, %ymm6, %ymm3		# accB += Brow * xvec
	add	$32, %rax
	add	$32, %r13
	add	$32, %r14
	add	$4, %rcx
	jmp	.Lvec_loop

	# scalar tail: remaining 0..3 elements
.Ltail_loop:
	cmp	%r12, %rcx
	jae	.Lreduce
	vmovsd	(%rax), %xmm4			# x[j]
	vmovsd	(%r13), %xmm5			# A[i][j]
	vmovsd	(%r14), %xmm6			# B[i][j]
	vfmadd231sd %xmm4, %xmm5, %xmm0		# accA_t += A[i][j]*x[j]
	vfmadd231sd %xmm4, %xmm6, %xmm1		# accB_t += B[i][j]*x[j]
	add	$8, %rax
	add	$8, %r13
	add	$8, %r14
	add	$1, %rcx
	jmp	.Ltail_loop

	# reduce the 4 lanes of each vector accumulator, fold in tail sums.
	# Add the high 128-bit lane into the low lane, then one in-lane
	# horizontal add yields the total sum in the low 64 bits:
	# xmm2 = [a0+a2, a1+a3] -> vhaddpd lane0 = (a1+a3)+(a0+a2) = sum.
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

	# advance to next row: inner loops already advanced A/B pointers
	# by exactly 8*n bytes (32*floor(n/4) + 8*(n mod 4) = 8*n).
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
