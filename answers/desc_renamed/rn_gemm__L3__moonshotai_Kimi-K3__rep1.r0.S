	.text
	.globl	blend_product
	.type	blend_product, @function

# void blend_product(double *P, const double *U, double s, const double *V,
#                    long rows, double t, long cols, long inner)
#
# System V calling convention:
#   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows,
#   xmm1 = t, r8 = cols, r9 = inner
#
# All matrices are column-major:  M(i,j) = M[j*nrows + i]
# Computes:  P = t * P + s * (U * V)

blend_product:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Broadcast the scalars into permanent vector registers (AVX2).
	vbroadcastsd	%xmm0, %ymm2		# ymm2 = [s, s, s, s]
	vbroadcastsd	%xmm1, %ymm3		# ymm3 = [t, t, t, t]
	# (xmm0 = s and xmm1 = t remain available for scalar remainder work)

	leaq	(,%rcx,8), %r14			# r14 = 8*rows  (column stride of P,U)
	leaq	(,%r9,8),  %r15			# r15 = 8*inner (column stride of V)

	movq	%rdi, %rbp			# rbp = &P[0,j], advances by 8*rows
	movq	%rdx, %r12			# r12 = &V[0,j], advances by 8*inner
	xorl	%ebx, %ebx			# rbx = j = 0

.Ljloop:
	xorl	%r13d, %r13d			# r13 = i*8, byte offset within column

	# ---- 4-wide AVX blocks over the rows of column j ----
.Liblock:
	leaq	32(%r13), %rax
	cmpq	%r14, %rax
	ja	.Litail				# fewer than 4 rows left

	vxorpd	%ymm4, %ymm4, %ymm4		# accumulator = 0
	movq	%rsi, %r11			# r11 = &U[0,k], advances by 8*rows
	xorl	%r10d, %r10d			# r10 = k = 0
.Lkloop_vec:
	vbroadcastsd	(%r12,%r10,8), %ymm5	# ymm5 = V(k,j) in all lanes (AVX)
	vmulpd	%ymm2, %ymm5, %ymm5		# ymm5 = s * V(k,j)
	vmovupd	(%r11,%r13), %ymm6		# ymm6 = U(i..i+3, k)
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4		# acc += s*V(k,j)*U(i..i+3,k)
	addq	%r14, %r11
	incq	%r10
	cmpq	%r9, %r10
	jb	.Lkloop_vec

	vmulpd	(%rbp,%r13), %ymm3, %ymm5	# ymm5 = t * P(i..i+3, j)
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbp,%r13)		# store t*P + s*(U*V) block

	addq	$32, %r13
	jmp	.Liblock

	# ---- scalar remainder for the last rows%4 elements ----
.Litail:
	cmpq	%r14, %r13
	jae	.Ljnext				# column j finished

	xorpd	%xmm4, %xmm4			# accumulator = 0 (SSE2)
	movq	%rsi, %r11			# r11 = &U[0,k]
	xorl	%r10d, %r10d			# k = 0
.Lkloop_scalar:
	vmovsd	(%r12,%r10,8), %xmm5		# xmm5 = V(k,j)
	vmulsd	%xmm0, %xmm5, %xmm5		# xmm5 = s * V(k,j)
	vmulsd	(%r11,%r13), %xmm5, %xmm5	# xmm5 = s*V(k,j)*U(i,k)
	vaddsd	%xmm5, %xmm4, %xmm4		# acc += ...
	addq	%r14, %r11
	incq	%r10
	cmpq	%r9, %r10
	jb	.Lkloop_scalar

	vmulsd	(%rbp,%r13), %xmm1, %xmm5	# xmm5 = t * P(i,j)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbp,%r13)		# store t*P + s*(U*V) element

	addq	$8, %r13
	jmp	.Litail

.Ljnext:
	addq	%r14, %rbp			# advance to next column of P
	addq	%r15, %r12			# advance to next column of V
	incq	%rbx
	cmpq	%r8, %rbx
	jb	.Ljloop

	vzeroupper				# avoid SSE/AVX transition penalty
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	blend_product, .-blend_product
	.section	.note.GNU-stack,"",@progbits
