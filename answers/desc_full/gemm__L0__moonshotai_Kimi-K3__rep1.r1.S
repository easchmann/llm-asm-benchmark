	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	vbroadcastsd	%xmm1, %ymm1		# ymm1 = beta in all lanes (AVX2)

	xor	%ebx, %ebx			# i = 0
.Li_loop:
	cmp	%rdi, %rbx
	jge	.Ldone

	mov	%rbx, %rax
	imul	%rsi, %rax
	lea	(%rcx,%rax,8), %r14		# r14 = &C[i*nj]

	mov	%rbx, %rax
	imul	%rdx, %rax
	lea	(%r8,%rax,8), %r15		# r15 = &A[i*nk]

	# C[i*nj + j] *= beta for j = 0..nj-1
	xor	%r12d, %r12d			# j = 0
.Lscale_vec:
	lea	4(%r12), %rax
	cmp	%rsi, %rax
	jg	.Lscale_rem
	vmovupd	(%r14,%r12,8), %ymm4
	vmulpd	%ymm4, %ymm1, %ymm4
	vmovupd	%ymm4, (%r14,%r12,8)
	add	$4, %r12
	jmp	.Lscale_vec
.Lscale_rem:
	cmp	%rsi, %r12
	jge	.Lscale_done
	movsd	(%r14,%r12,8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, (%r14,%r12,8)
	inc	%r12
	jmp	.Lscale_rem
.Lscale_done:

	xor	%r13d, %r13d			# k = 0
.Lk_loop:
	cmp	%rdx, %r13
	jge	.Lnext_i

	mov	%r13, %rax
	imul	%rsi, %rax
	lea	(%r9,%rax,8), %r10		# r10 = &B[k*nj]

	movsd	(%r15,%r13,8), %xmm2
	mulsd	%xmm0, %xmm2			# xmm2 = alpha * A[i*nk+k]
	vbroadcastsd	%xmm2, %ymm2

	xor	%r12d, %r12d			# j = 0
.Lj_vec:
	lea	4(%r12), %rax
	cmp	%rsi, %rax
	jg	.Lj_rem
	vmovupd	(%r10,%r12,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	(%r14,%r12,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%r12,8)
	add	$4, %r12
	jmp	.Lj_vec
.Lj_rem:
	cmp	%rsi, %r12
	jge	.Lj_done
	movsd	(%r10,%r12,8), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	(%r14,%r12,8), %xmm4
	movsd	%xmm4, (%r14,%r12,8)
	inc	%r12
	jmp	.Lj_rem
.Lj_done:
	inc	%r13
	jmp	.Lk_loop

.Lnext_i:
	inc	%rbx
	jmp	.Li_loop

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
