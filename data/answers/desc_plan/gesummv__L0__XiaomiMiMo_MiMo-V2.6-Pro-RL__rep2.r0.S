# gesummv.S  --  x86-64 AVX implementation of gesummv
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# System V AMD64:  rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#                  rcx = tmp, r8 = x, r9 = y
#
# Row i is processed as:
#   sA = sum_j A[i*n+j] * x[j]   -> tmp[i]
#   sB = sum_j B[i*n+j] * x[j]
#   y[i] = alpha * sA + beta * sB

	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Broadcast alpha and beta across all four lanes of ymm0 / ymm1.
	vbroadcastsd %xmm0, %ymm0
	vbroadcastsd %xmm1, %ymm1

	# r11 = n & ~3  (columns handled by the vector loop)
	movq	%rdi, %r11
	andq	$-4, %r11

	# r10 = number of rows remaining (do-while style, n >= 1)
	movq	%rdi, %r10

.Lrow:
	testq	%r10, %r10
	jz	.Ldone

	# zero the 4-wide accumulators
	vpxor	%ymm2, %ymm2, %ymm2	# A-side partial sums
	vpxor	%ymm3, %ymm3, %ymm3	# B-side partial sums

	xorl	%eax, %eax		# j = 0

	cmpq	%r11, %rax
	jae	.Lreduce

	# ---- vector loop: columns j .. j+3 -----------------------------
.Lvec:
	vmovupd	(%rsi,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rdx,%rax,8), %ymm5	# B[i][j..j+3]
	vmovupd	(%r8,%rax,8),  %ymm6	# x[j..j+3]

	vmulpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm6, %ymm5, %ymm5

	vaddpd	%ymm2, %ymm4, %ymm2
	vaddpd	%ymm3, %ymm5, %ymm3

	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lvec

	# ---- horizontal reduction of the 4-lane accumulators ------------
.Lreduce:
	vhaddpd		%ymm2, %ymm2, %ymm7	# {(a0+a1),(a0+a1),(a2+a3),(a2+a3)}
	vextractf128	$1, %ymm7, %xmm8
	vaddsd		%xmm7, %xmm8, %xmm8	# (a0+a1) + (a2+a3)

	vhaddpd		%ymm3, %ymm3, %ymm7
	vextractf128	$1, %ymm7, %xmm9
	vaddsd		%xmm7, %xmm9, %xmm9	# (b0+b1) + (b2+b3)

	# ---- scalar tail: columns n_vec .. n-1 (at most 3) --------------
	cmpq	%rdi, %rax
	jae	.Lrowend

.Ltail:
	vmovsd	(%r8,%rax,8),  %xmm6	# x[j]
	vmovsd	(%rsi,%rax,8), %xmm4	# A[i][j]
	vmovsd	(%rdx,%rax,8), %xmm5	# B[i][j]

	vmulsd	%xmm6, %xmm4, %xmm4
	vmulsd	%xmm6, %xmm5, %xmm5

	vaddsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm5, %xmm9, %xmm9

	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail

	# ---- finish the row --------------------------------------------
.Lrowend:
	vmovsd	%xmm8, (%rcx)		# tmp[i] = sA

	vmulsd	%xmm8, %xmm0, %xmm10	# t = alpha * sA   (xmm0 lane 0 = alpha)
	vmulsd	%xmm9, %xmm1, %xmm11	# u = beta  * sB   (xmm1 lane 0 = beta)
	vaddsd	%xmm11, %xmm10, %xmm10	# y[i] = t + u
	vmovsd	%xmm10, (%r9)

	# advance pointers to the next row
	leaq	(%rsi,%rdi,8), %rsi	# A row stride = 8*n
	leaq	(%rdx,%rdi,8), %rdx	# B row stride = 8*n
	addq	$8, %rcx		# &tmp[i+1]
	addq	$8, %r9			# &y[i+1]

	decq	%r10
	jmp	.Lrow

.Ldone:
	ret

	.size gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
