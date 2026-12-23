	.section .note.GNU-stack,"",@progbits

	.text
	.globl gemm
	.type gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12

	# --- fixed values -------------------------------------------------
	# rdi = remaining rows of C
	# rsi = 8*nj   (row stride of C and B, also end offset of a row)
	# rbx = 8*(nj & -4)  (byte limit of the vector part)
	# r12 = nk     (k loop counter reset value)
	# rcx = current row of C, r8 = current row of A, r9 = base of B
	# xmm0 = alpha, xmm1 = beta (never overwritten)
	movq	%rdx, %r12
	shlq	$3, %rsi
	movq	%rsi, %rbx
	andq	$-32, %rbx

	vbroadcastsd	%xmm1, %ymm5		# beta in all four lanes

	# ==== for each row i of C =========================================
.Lrow:
	# ---- C[i][:] *= beta -------------------------------------------
	xorl	%eax, %eax			# byte offset of j
.Lbeta_vec:
	cmpq	%rbx, %rax
	jae	.Lbeta_sca
	vmovupd	(%rcx,%rax,1), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,1)
	addq	$32, %rax
	jmp	.Lbeta_vec

.Lbeta_sca:
	cmpq	%rsi, %rax
	jae	.Lk_init
	vmovsd	(%rcx,%rax,1), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,1)
	addq	$8, %rax
	jmp	.Lbeta_sca

	# ---- C[i][:] += s * B[k][:] for all k ---------------------------
.Lk_init:
	movq	%r8, %r11			# r11 -> A[i][k]
	movq	%r9, %r10			# r10 -> B[k][:]
	movq	%r12, %rdx			# k counter = nk
.Lk:
	testq	%rdx, %rdx
	jz	.Lrow_next

	vmovsd	(%r11), %xmm2			# A[i][k]
	vmulsd	%xmm0, %xmm2, %xmm2		# s = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax
.Lkacc_vec:
	cmpq	%rbx, %rax
	jae	.Lkacc_sca
	vmovupd	(%r10,%rax,1), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,1), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,1)
	addq	$32, %rax
	jmp	.Lkacc_vec

.Lkacc_sca:
	cmpq	%rsi, %rax
	jae	.Lk_next
	vmovsd	(%r10,%rax,1), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,1), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,1)
	addq	$8, %rax
	jmp	.Lkacc_sca

.Lk_next:
	addq	$8, %r11			# next element of A[i][:]
	addq	%rsi, %r10			# next row of B
	decq	%rdx
	jmp	.Lk

	# ---- advance to the next row ------------------------------------
.Lrow_next:
	movq	%r11, %r8			# A row advanced by 8*nk
	addq	%rsi, %rcx			# next row of C
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size gemm, .-gemm
