	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Arguments (System V AMD64):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# One fused pass over A (row i per outer iteration):
#   x1[i] += sum_j A[i][j] * y_1[j]     (4-lane vectorized reduction)
#   x2[j] += A[i][j] * y_2[i]  for all j (broadcast y_2[i], unit stride)
#
# Working registers:
#   rbx = 8*n  (row stride in bytes; callee-saved, pushed/popped)
#   rax = n & -4  (vector-loop bound for j)
#   r9  = running row pointer into A (advanced one row per iteration)
#   r10 = i,  r11 = j
#   ymm0 = y_2[i] broadcast to all lanes (lane 0 used by scalar tail)
#   ymm1 = block of A's row
#   ymm2 = block of y_1 / product scratch
#   ymm3 = 4-lane dot-product accumulator (zeroed per row)
#   ymm4 = x2 block / reduction scratch
#   ymm5 = product scratch
# Only caller-saved state (besides rbx) is used; no calls are made.

mvt:
	pushq	%rbx
	leaq	(,%rdi,8), %rbx			# rbx = 8*n (row stride, bytes)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n4 = n & -4
	xorl	%r10d, %r10d			# i = 0

.Lrow:
	vxorpd	%ymm3, %ymm3, %ymm3		# accumulator = 0
	vbroadcastsd (%r8,%r10,8), %ymm0	# ymm0 = y_2[i] in all lanes
	xorl	%r11d, %r11d			# j = 0

	# ---- vector loop: 4 doubles per step, j = 0,4,...,n4-4 ----
	cmpq	%rax, %r11
	jae	.Lvec_done
.Lvec:
	vmovupd	(%r9,%r11,8), %ymm1		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm2		# y_1[j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3		# acc += A * y_1
	vmovupd	(%rdx,%r11,8), %ymm4		# x2[j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm5		# A * y_2[i]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11,8)		# x2 += A * y_2[i]
	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvec
.Lvec_done:

	# ---- horizontal sum of ymm3 into xmm3 lane 0 ----
	# (must happen before the scalar tail: VEX.128 ops on xmm3
	#  would zero lanes 1..3 of ymm3)
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3		# lanes: l0+l2, l1+l3
	vunpckhpd %xmm3, %xmm3, %xmm4		# xmm4 lane0 <- xmm3 lane1
	vaddsd	%xmm4, %xmm3, %xmm3		# lane0 = full vector sum

	# ---- scalar remainder loop: n - n4 elements (0..3) ----
	cmpq	%rdi, %r11
	jae	.Lrem_done
.Lrem:
	vmovsd	(%r9,%r11,8), %xmm5		# A[i][j]
	vmovsd	(%rcx,%r11,8), %xmm2		# y_1[j]
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3		# acc += A * y_1
	vmulsd	%xmm0, %xmm5, %xmm5		# A * y_2[i]
	vmovsd	(%rdx,%r11,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)		# x2[j] += A * y_2[i]
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lrem
.Lrem_done:

	# ---- row complete: x1[i] += dot product ----
	vaddsd	(%rsi,%r10,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rsi,%r10,8)

	addq	%rbx, %r9			# advance one row of A
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
