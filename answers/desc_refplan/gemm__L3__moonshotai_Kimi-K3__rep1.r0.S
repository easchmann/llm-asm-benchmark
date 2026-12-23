	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   rdi = ni (row counter)          rsi = nj
#   rdx = nk                        rcx = current C row
#   r8  = current A row             r9  = B (base)
#   r10 = current B row             r11 = k
#   rax = column index j            rbx = nj & -4 (end of vector columns)
#   xmm0 = alpha, xmm1 = beta, ymm5 = beta broadcast to 4 lanes
#   ymm2 = alpha*A[i][k] broadcast, ymm3/ymm4 = temporaries

gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx
	vbroadcastsd	%xmm1, %ymm5

.Lrow_loop:
	# scale the current C row by beta
	xorq	%rax, %rax		# j = 0
.Lscale_vec:
	cmpq	%rbx, %rax		# j < nj&-4 ?
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax		# j < nj ?
	jge	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_done:

	# for k = 0 .. nk-1:  C[i][:] += alpha*A[i][k] * B[k][:]
	movq	%r9, %r10		# r10 = &B[0][0]
	xorq	%r11, %r11		# k = 0
.Lk_loop:
	cmpq	%rdx, %r11		# k < nk ?
	jge	.Lrow_next
	vmovsd	(%r8,%r11,8), %xmm2	# A[i][k]
	vmulsd	%xmm0, %xmm2, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2
	xorq	%rax, %rax		# j = 0
.Lk_vec:
	cmpq	%rbx, %rax		# j < nj&-4 ?
	jge	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax		# j < nj ?
	jge	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lk_scalar
.Lk_next:
	addq	$1, %r11
	leaq	(%r10,%rsi,8), %r10	# next row of B
	jmp	.Lk_loop

.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	# next row of C
	leaq	(%r8,%rdx,8), %r8	# next row of A
	decq	%rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret

	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
