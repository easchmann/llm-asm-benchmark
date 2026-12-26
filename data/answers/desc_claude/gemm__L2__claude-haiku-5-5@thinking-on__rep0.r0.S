	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# Register use:
#   r12 = ni, r13 = nj, r14 = nk, r15 = C, rbx = A, rbp = B
#   r10 = i, r11 = k, rax = j
#   rdi = &C[i][0], rsi = &A[i][0], r8 = &B[k][0]
#   ymm2 = broadcast(beta), ymm5 = broadcast(alpha*A[i][k])
#
# Algorithm (row-major, i-k-j order):
#   for i:
#     C[i][:] *= beta
#     for k:
#       t = alpha * A[i][k]
#       C[i][:] += t * B[k][:]

gemm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# ni
	mov	%rsi, %r13		# nj
	mov	%rdx, %r14		# nk
	mov	%rcx, %r15		# C
	mov	%r8, %rbx		# A
	mov	%r9, %rbp		# B

	xor	%r10, %r10		# i = 0

.Li_loop:
	cmp	%r12, %r10
	jge	.Ldone

	# rdi = &C[i][0]
	mov	%r10, %rdi
	imul	%r13, %rdi
	shl	$3, %rdi
	add	%r15, %rdi

	# rsi = &A[i][0]
	mov	%r10, %rsi
	imul	%r14, %rsi
	shl	$3, %rsi
	add	%rbx, %rsi

	# ---- Scale C[i][:] by beta ----
	vbroadcastsd	%xmm1, %ymm2
	mov	%r13, %rcx
	sub	$4, %rcx		# rcx = nj - 4
	xor	%rax, %rax

.Lscale4:
	cmp	%rcx, %rax
	jg	.Lscale1
	vmovupd	(%rdi,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%rax,8)
	add	$4, %rax
	jmp	.Lscale4

.Lscale1:
	cmp	%r13, %rax
	jge	.Lscale_done
	vmulsd	(%rdi,%rax,8), %xmm1, %xmm3
	vmovsd	%xmm3, (%rdi,%rax,8)
	inc	%rax
	jmp	.Lscale1

.Lscale_done:
	# ---- Accumulate over k ----
	xor	%r11, %r11		# k = 0

.Lk_loop:
	cmp	%r14, %r11
	jge	.Lk_done

	# t = alpha * A[i][k]
	vmovsd	(%rsi,%r11,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vbroadcastsd	%xmm4, %ymm5

	# r8 = &B[k][0]
	mov	%r11, %r8
	imul	%r13, %r8
	shl	$3, %r8
	add	%rbp, %r8

	# rcx = nj - 4 (recomputed; rcx is scratch)
	mov	%r13, %rcx
	sub	$4, %rcx
	xor	%rax, %rax

.Lj4:
	cmp	%rcx, %rax
	jg	.Lj1
	vmovupd	(%r8,%rax,8), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	(%rdi,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%rdi,%rax,8)
	add	$4, %rax
	jmp	.Lj4

.Lj1:
	cmp	%r13, %rax
	jge	.Lj_done
	vmovsd	(%r8,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	(%rdi,%rax,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%rdi,%rax,8)
	inc	%rax
	jmp	.Lj1

.Lj_done:
	inc	%r11
	jmp	.Lk_loop

.Lk_done:
	inc	%r10
	jmp	.Li_loop

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
