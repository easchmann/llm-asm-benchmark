# gemm.S  --  C = alpha*A*B + beta*C
# System V AMD64:
#   rdi = ni, rsi = nj, rdx = nk,
#   xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
# Loop order i -> k -> j, innermost j vectorized 4-wide with AVX.
# k = 0 is peeled to fold in the beta scaling; k = 1..nk-1 accumulate.

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	vbroadcastsd %xmm0, %ymm12		# ymm12 = {alpha,alpha,alpha,alpha}
	vbroadcastsd %xmm1, %ymm13		# ymm13 = {beta,beta,beta,beta}

	mov	%rsi, %r15
	and	$-4, %r15			# r15 = nj & ~3  (vector j-bound)

	mov	%rcx, %rbx			# rbx = &C[i][0]
	mov	%r8, %r10			# r10 = &A[i][0]
	xor	%r12, %r12			# i = 0

.L_i_loop:
	mov	%r9, %r11			# r11 = &B[0][0]

# ---- peeled k = 0:  C[i][j] = beta*C[i][j] + a*B[0][j] ----
	vbroadcastsd (%r10), %ymm15		# A[i][0] in all lanes
	vmulpd	%ymm12, %ymm15, %ymm15		# ymm15 = a = alpha*A[i][0]

	xor	%r14, %r14			# j = 0
.L_p_vec:
	cmp	%r15, %r14
	jae	.L_p_tail
	vmovupd	(%rbx,%r14,8), %ymm1		# C[i][j..j+3]
	vmulpd	%ymm13, %ymm1, %ymm1		# beta*C
	vmulpd	(%r11,%r14,8), %ymm15, %ymm0	# a*B[0][j..j+3]
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%r14,8)
	add	$4, %r14
	jmp	.L_p_vec
.L_p_tail:
	cmp	%rsi, %r14
	jae	.L_p_done
	vmovsd	(%rbx,%r14,8), %xmm1		# C[i][j]
	vmulsd	%xmm13, %xmm1, %xmm1		# beta*C[i][j]
	vmulsd	(%r11,%r14,8), %xmm15, %xmm0	# a*B[0][j]
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%r14,8)
	add	$1, %r14
	jmp	.L_p_tail
.L_p_done:

# ---- k = 1 .. nk-1:  C[i][j] += a*B[k][j] ----
	mov	$1, %r13			# k = 1
.L_k_loop:
	cmp	%rdx, %r13
	jae	.L_k_done
	lea	(%r11,%rsi,8), %r11		# r11 = &B[k][0]
	vbroadcastsd (%r10,%r13,8), %ymm15	# A[i][k] in all lanes
	vmulpd	%ymm12, %ymm15, %ymm15		# ymm15 = a = alpha*A[i][k]

	xor	%r14, %r14			# j = 0
.L_k_vec:
	cmp	%r15, %r14
	jae	.L_k_tail
	vmovupd	(%rbx,%r14,8), %ymm1		# C[i][j..j+3]
	vmulpd	(%r11,%r14,8), %ymm15, %ymm0	# a*B[k][j..j+3]
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%r14,8)
	add	$4, %r14
	jmp	.L_k_vec
.L_k_tail:
	cmp	%rsi, %r14
	jae	.L_k_next
	vmulsd	(%r11,%r14,8), %xmm15, %xmm0	# a*B[k][j]
	vaddsd	(%rbx,%r14,8), %xmm0, %xmm0	# += C[i][j]
	vmovsd	%xmm0, (%rbx,%r14,8)
	add	$1, %r14
	jmp	.L_k_tail
.L_k_next:
	inc	%r13
	jmp	.L_k_loop
.L_k_done:

	lea	(%rbx,%rsi,8), %rbx		# advance C row: rbx += 8*nj
	lea	(%r10,%rdx,8), %r10		# advance A row: r10 += 8*nk
	inc	%r12
	cmp	%rdi, %r12
	jb	.L_i_loop

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
