	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = nj & ~3: end of vector part over columns
	vbroadcastsd	%xmm1, %ymm5	# ymm5 = beta in all four lanes

.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone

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
	jge	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar
.Lscale_done:

	# ---- accumulate alpha * A[i][k] * B[k][:] over k ----
	xorl	%r11d, %r11d		# k = 0
	movq	%r9, %r10		# r10 -> row k of B
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lk_done

	vmovsd	(%r8,%r11,8), %xmm2	# A[i][k]
	vmulsd	%xmm0, %xmm2, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2	# ymm2 = s in all four lanes

	xorl	%eax, %eax		# j = 0
.Lacc_vec:
	cmpq	%rbx, %rax
	jge	.Lacc_scalar
	vmovupd	(%r10,%rax,8), %ymm3	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4	# C[i][j..j+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vec
.Lacc_scalar:
	cmpq	%rsi, %rax
	jge	.Lacc_done
	vmovsd	(%r10,%rax,8), %xmm3	# B[k][j]
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4	# C[i][j]
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lacc_scalar
.Lacc_done:
	leaq	(%r10,%rsi,8), %r10	# next row of B
	incq	%r11
	jmp	.Lk_loop
.Lk_done:
	leaq	(%rcx,%rsi,8), %rcx	# next row of C
	leaq	(%r8,%rdx,8), %r8	# next row of A
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
