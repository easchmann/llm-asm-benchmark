	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
# xmm0 = alpha, xmm1 = beta
gemm:
	pushq	%rbx

	# rbx = nj & -4 : one-past the columns handled by 4-wide vectors
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# ymm5 = beta in all four lanes (xmm0/xmm1 kept for scalar work)
	vbroadcastsd	%xmm1, %ymm5

.Lrow_loop:
	# ---- scale current row of C by beta ----
	xorl	%eax, %eax		# j = 0
.Lscale_vec:
	cmpq	%rbx, %rax
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_start
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

	# ---- accumulate alpha * A[i][k] * B[k][j] over k ----
.Lk_start:
	xorl	%r11d, %r11d		# k = 0
	movq	%r9, %r10		# r10 = &B[k][0], starts at B
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lrow_next

	# s = alpha * A[i][k]; xmm2 = s, ymm2 = s in all four lanes
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		# j = 0
.Lupdate_vec:
	cmpq	%rbx, %rax
	jge	.Lupdate_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vec
.Lupdate_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lupdate_scalar

.Lk_next:
	leaq	(%r10,%rsi,8), %r10	# row k+1 of B
	incq	%r11
	jmp	.Lk_loop

.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	# row i+1 of C
	leaq	(%r8,%rdx,8), %r8	# row i+1 of A
	decq	%rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
