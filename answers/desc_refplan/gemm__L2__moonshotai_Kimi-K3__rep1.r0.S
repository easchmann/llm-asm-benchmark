	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
gemm:
	pushq	%rbx

	# rbx = nj rounded down to a multiple of 4 (end of vector part)
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# ymm5 = beta broadcast to all four lanes (AVX-only form)
	vmovddup	%xmm1, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5

	# rdi counts the remaining rows (ni >= 1, so do-while is fine)
.Lrow_loop:
	# ---------- scale current C row by beta ----------
	xorl	%eax, %eax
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
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_done:

	# ---------- accumulate alpha * A[i][k] * B[k][j] ----------
	xorl	%r11d, %r11d		# r11 = k
	movq	%r9, %r10		# r10 = &row k of B
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lk_done

	# s = alpha * A[i][k]
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	# broadcast s into ymm2
	vmovddup	%xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2

	xorl	%eax, %eax
.Lk_vec:
	cmpq	%rbx, %rax
	jge	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lk_scalar
.Lk_next:
	leaq	(%r10,%rsi,8), %r10	# next row of B
	addq	$1, %r11
	jmp	.Lk_loop
.Lk_done:

	# advance to the next row of C and A
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	subq	$1, %rdi
	jnz	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
