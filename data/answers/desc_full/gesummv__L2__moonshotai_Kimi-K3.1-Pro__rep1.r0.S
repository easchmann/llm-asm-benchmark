	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V argument registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = largest multiple of 4 <= n
	xorl	%r10d, %r10d		# r10 = row index i

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# vector accumulator for A*x
	vxorpd	%ymm3, %ymm3, %ymm3	# vector accumulator for B*x
	xorl	%eax, %eax		# rax = column index j

	cmpq	%r11, %rax
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	(%r8,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lvector_loop

.Lreduce:
	# Horizontally sum the four lanes of each accumulator.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

.Ltail_test:
	cmpq	%rdi, %rax
	jge	.Lstore_result

	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	(%r8,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	(%r8,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	jmp	.Ltail_test

.Lstore_result:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot(A[i], x)
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * dot(B[i], x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	leaq	(%rsi,%rdi,8), %rsi	# advance to the next row of A
	leaq	(%rdx,%rdi,8), %rdx	# advance to the next row of B
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
