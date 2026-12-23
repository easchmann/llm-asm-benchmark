	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector column bound)
	xorl	%r10d, %r10d		# i = 0

.row_loop:
	cmpq	%rdi, %r10
	jge	.done

	# accumulators for this row
	vxorpd	%ymm2, %ymm2, %ymm2	# sum for A row
	vxorpd	%ymm3, %ymm3, %ymm3	# sum for B row

	xorl	%r11d, %r11d		# j = 0

.vec_loop:
	cmpq	%rax, %r11
	jge	.vec_done
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.vec_loop
.vec_done:

	# reduce ymm2 to a scalar in xmm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# reduce ymm3 to a scalar in xmm3
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.scalar_loop:
	cmpq	%rdi, %r11
	jge	.scalar_done
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# sumA += A[i][j]*x[j]
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	# sumB += B[i][j]*x[j]
	incq	%r11
	jmp	.scalar_loop
.scalar_done:

	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = sumA
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * sumA
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * sumB
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i] = alpha*tmp[i] + beta*sumB

	# advance row pointers by n doubles
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	incq	%r10
	jmp	.row_loop

.done:
	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
