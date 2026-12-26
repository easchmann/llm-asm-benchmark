	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# The implementation scales each row of C by beta, then performs the
# products in i-k-j order.  Four columns are processed at once with AVX,
# with scalar loops handling the remaining columns.

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		# remaining rows of C/A
	movq	%rdx, %rbx		# nk
	movq	%rsi, %r15		# nj
	movq	%rcx, %r12		# current C row
	movq	%r8,  %r13		# current A row
	movq	%r9,  %r14		# B base
	leaq	0(,%rsi,8), %r9		# row size in bytes (nj * 8)

	vbroadcastsd	%xmm1, %ymm15	# four copies of beta

	testq	%rbp, %rbp
	je	.Ldone

.Lrow_loop:
	# Scale the current row of C by beta.
	movq	%r12, %rax		# C pointer
	movq	%r15, %rcx		# columns remaining

.Lscale_vector_test:
	cmpq	$4, %rcx
	jb	.Lscale_scalar_test

	vmovupd	(%rax), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)

	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Lscale_vector_test

.Lscale_scalar_test:
	testq	%rcx, %rcx
	je	.Lsetup_k_loop

.Lscale_scalar_loop:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)

	addq	$8, %rax
	decq	%rcx
	jne	.Lscale_scalar_loop

.Lsetup_k_loop:
	movq	%rbx, %r10		# k iterations remaining
	movq	%r13, %r11		# pointer to A(i,k)
	movq	%r14, %r8		# pointer to B(k,0)

	testq	%r10, %r10
	je	.Lrow_done

.Lk_loop:
	# Form alpha * A(i,k), then broadcast it for vector updates.
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm3

	movq	%r12, %rax		# C(i,0)
	movq	%r8, %rcx		# B(k,0)
	movq	%r15, %rdx		# columns remaining

.Laccum_vector_test:
	cmpq	$4, %rdx
	jb	.Laccum_scalar_test

	vmovupd	(%rcx), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rax), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rax)

	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdx
	jmp	.Laccum_vector_test

.Laccum_scalar_test:
	testq	%rdx, %rdx
	je	.Lnext_k

.Laccum_scalar_loop:
	vmovsd	(%rcx), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%rax), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rax)

	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jne	.Laccum_scalar_loop

.Lnext_k:
	addq	$8, %r11		# next element of A row
	addq	%r9, %r8		# next row of B
	decq	%r10
	jne	.Lk_loop

.Lrow_done:
	addq	%r9, %r12		# next row of C
	leaq	(%r13,%rbx,8), %r13	# next row of A
	decq	%rbp
	jne	.Lrow_loop

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
