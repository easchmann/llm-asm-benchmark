	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
#
# For each row i of C:
#   scale C[i][:] by beta (vector of 4 then scalar remainder)
#   for k in 0..nk-1:  C[i][:] += alpha*A[i][k] * B[k][:]
#
# Registers:
#   rbx = nj & -4  (end of 4-wide vector part; callee-saved)
#   rdi = remaining rows;  rcx = current C row;  r8 = current A row
#   r11 = k;  r10 = current B row;  rax = column index j
#   ymm5 = beta x4;  xmm0 = alpha, xmm1 = beta (kept for scalar parts)
#   ymm2/xmm2 = alpha*A[i][k] broadcast/scalar;  ymm3, ymm4 = temporaries

gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx			# rbx = nj rounded down to multiple of 4
	vbroadcastsd %xmm1, %ymm5		# ymm5 = {beta,beta,beta,beta}

.Lrow_loop:
	# ---- scale current row of C by beta ----
	xorl	%eax, %eax			# j = 0
.Lscale_vec:
	cmpq	%rbx, %rax
	jae	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm2		# C[i][j..j+3]
	vmulpd	%ymm5, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2		# beta * C[i][j]
	vmovsd	%xmm2, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar
.Lscale_done:

	# ---- accumulate over k ----
	xorl	%r11d, %r11d			# k = 0
	movq	%r9, %r10			# r10 = &B[0][0]
.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lk_done

	vmovsd	(%r8,%r11,8), %xmm2		# A[i][k]
	vmulsd	%xmm0, %xmm2, %xmm2		# s = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm2		# ymm2 = s x4 (xmm2 keeps s)

	xorl	%eax, %eax			# j = 0
.Lacc_vec:
	cmpq	%rbx, %rax
	jae	.Lacc_scalar
	vmovupd	(%r10,%rax,8), %ymm3		# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3		# s * B[k][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm4		# C[i][j..j+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vec
.Lacc_scalar:
	cmpq	%rsi, %rax
	jae	.Lacc_done
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3		# s * B[k][j]
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lacc_scalar
.Lacc_done:
	incq	%r11
	leaq	(%r10,%rsi,8), %r10		# r10 = &B[k+1][0]
	jmp	.Lk_loop
.Lk_done:

	leaq	(%rcx,%rsi,8), %rcx		# next C row
	leaq	(%r8,%rdx,8), %r8		# next A row
	decq	%rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
