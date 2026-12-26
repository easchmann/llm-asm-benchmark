	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register use inside:
#   rbx  = nj & -4        (end of the 4-wide vector part over columns)
#   rbp  = 8*nj           (byte stride of a row of B / C)
#   rdi  = rows of C remaining
#   rcx  -> current row of C, r8 -> current row of A
#   r11  = k, r10 -> row k of B, rax = column index j
#   ymm5 = beta broadcast to 4 lanes
#   xmm4 = s = alpha * A[i][k], ymm2 = s broadcast to 4 lanes
#   ymm3/ymm4, xmm3 = temporaries

gemm:
	push	%rbp
	push	%rbx

	mov	%rsi, %rbx
	and	$-4, %rbx		# rbx = nj & -4: bounds of vector part
	lea	(,%rsi,8), %rbp		# rbp = 8*nj: row stride (bytes)
	vbroadcastsd	%xmm1, %ymm5	# ymm5 = beta in all four lanes (AVX2)

.Lrow:					# one iteration per row i of C
	# ---- scale current row of C by beta ----
	xor	%eax, %eax		# j = 0
.Lscale_v:				# vector part: 4 columns at a time
	cmp	%rbx, %rax
	jae	.Lscale_s
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lscale_v
.Lscale_s:				# scalar part: remaining columns
	cmp	%rsi, %rax
	jae	.Lscale_e
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lscale_s
.Lscale_e:

	# ---- for k = 0 .. nk-1: C[i][:] += alpha*A[i][k] * B[k][:] ----
	mov	%r9, %r10		# r10 -> row k of B
	xor	%r11d, %r11d		# k = 0
.Lk:
	cmp	%rdx, %r11
	jae	.Lk_e
	vmovsd	(%r8,%r11,8), %xmm4	# A[i][k]
	vmulsd	%xmm0, %xmm4, %xmm4	# s = alpha * A[i][k]
	vbroadcastsd	%xmm4, %ymm2	# ymm2 = s in all four lanes (AVX2)

	xor	%eax, %eax		# j = 0
.Lupd_v:				# vector part: 4 columns at a time
	cmp	%rbx, %rax
	jae	.Lupd_s
	vmovupd	(%r10,%rax,8), %ymm3	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3	# s * B[k][j..j+3]
	vaddpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lupd_v
.Lupd_s:				# scalar part: remaining columns
	cmp	%rsi, %rax
	jae	.Lupd_e
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lupd_s
.Lupd_e:
	add	%rbp, %r10		# advance to next row of B
	inc	%r11
	jmp	.Lk
.Lk_e:

	add	%rbp, %rcx		# advance to next row of C
	lea	(,%rdx,8), %r10
	add	%r10, %r8		# advance to next row of A
	dec	%rdi
	jne	.Lrow

	vzeroupper
	pop	%rbx
	pop	%rbp
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
