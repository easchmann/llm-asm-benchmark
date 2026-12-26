	.text
	.globl	atax
	.type	atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# Uses only caller-saved registers; no stack frame, no calls.
atax:
	# r10 = n rounded down to a multiple of 4 (vector element count)
	movq	%rsi, %r10
	andq	$-4, %r10

	vxorpd	%ymm0, %ymm0, %ymm0	# zmm-zero constant for clearing y

	# ---- Loop 1: y[0..n-1] = 0 ----
	xorl	%eax, %eax		# j = 0
.Lzero_vec:
	cmpq	%r10, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%r8,%rax,8)	# y[j..j+3] = 0
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rsi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax,8)	# y[j] = 0 (n mod 4 elements)
	addq	$1, %rax
	jmp	.Lzero_tail
.Lzero_done:

	# ---- Loop 2: outer loop over rows (m >= 1, bottom-tested) ----
	# rdi = rows remaining, rdx = &A[i][0], r9 = &tmp[i]
.Lrow_loop:
	# ---- 2a: tmp[i] = sum_j A[i][j] * x[j] ----
	vxorpd	%ymm1, %ymm1, %ymm1	# 4-lane accumulator
	xorl	%eax, %eax		# j = 0
.Ldot_vec:
	cmpq	%r10, %rax
	jae	.Ldot_hsum
	vmovupd	(%rdx,%rax,8), %ymm3	# A[i][j..j+3]
	vmulpd	(%rcx,%rax,8), %ymm3, %ymm3	# A[i][j..j+3] * x[j..j+3]
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$4, %rax
	jmp	.Ldot_vec
.Ldot_hsum:
	# horizontal reduce ymm1 -> scalar in low lane of xmm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1	# [l0+l2, l1+l3]
	vunpckhpd	%xmm1, %xmm1, %xmm2	# [l1+l3, ...]
	vaddsd	%xmm2, %xmm1, %xmm1	# lane0 = full vector sum
.Ldot_tail:
	cmpq	%rsi, %rax
	jae	.Ldot_done
	vmovsd	(%rdx,%rax,8), %xmm3	# A[i][j]
	vmulsd	(%rcx,%rax,8), %xmm3, %xmm3	# * x[j]
	vaddsd	%xmm3, %xmm1, %xmm1
	addq	$1, %rax
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	%xmm1, (%r9)		# tmp[i] = dot product

	# ---- 2b: y[j] += A[i][j] * tmp[i] for all j ----
	vbroadcastsd	(%r9), %ymm2	# ymm2 = tmp[i] in all 4 lanes
	xorl	%eax, %eax		# j = 0
.Lupd_vec:
	cmpq	%r10, %rax
	jae	.Lupd_tail
	vmovupd	(%r8,%rax,8), %ymm3	# y[j..j+3]
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm4	# tmp[i] * A[i][j..j+3]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)	# store y[j..j+3]
	addq	$4, %rax
	jmp	.Lupd_vec
.Lupd_tail:
	cmpq	%rsi, %rax
	jae	.Lupd_done
	vmovsd	(%r8,%rax,8), %xmm3	# y[j]
	vmulsd	(%rdx,%rax,8), %xmm2, %xmm4	# tmp[i] * A[i][j]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)	# store y[j]
	addq	$1, %rax
	jmp	.Lupd_tail
.Lupd_done:

	# advance to next row: rdx += 8*n, r9 += 8
	leaq	(%rdx,%rsi,8), %rdx
	addq	$8, %r9
	subq	$1, %rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax
