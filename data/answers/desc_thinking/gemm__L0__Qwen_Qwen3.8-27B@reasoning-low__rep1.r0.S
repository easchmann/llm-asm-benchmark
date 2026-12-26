	.globl gemm
	.text
	.type gemm, @function

gemm:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r9
	push %r10
	push %r11
	push %r12
	push %r13
	push %r14
	push %r15

	# Save arguments (System V AMD64 ABI)
	# %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta
	# %rcx=C, %r8=A, %r9=B
	mov %rdi, %r13      # r13 = ni
	mov %rsi, %r14      # r14 = nj
	mov %rdx, %r15      # r15 = nk
	mov %rcx, %r12      # r12 = C
	mov %r8,  %r10      # r10 = A
	mov %r9,  %r11      # r11 = B

	# Compute nj/4 and nj%4
	mov %r14, %rax
	mov $3, %rcx
	and %rcx, %rax
	mov %rax, %r9       # r9 = nj % 4  (tail length)
	shr $2, %rax
	mov %rax, %rbx      # rbx = nj / 4  (number of 4-wide groups)

	# ymm2 = [beta, beta, beta, beta]
	vpbroadcastsd %xmm1, %ymm2

	# ---- i loop ----
	xor %rax, %rax
	test %r13, %r13
	je .Ldone
.Li_loop:
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	mov %rax, %rcx
	imul %r14, %rcx
	lea (%r12, %rcx, 8), %rsi

	mov %rax, %rcx
	imul %r15, %rcx
	lea (%r10, %rcx, 8), %rdi

	# --- Scale C row by beta ---
	xor %rcx, %rcx
	test %rbx, %rbx
	je .Lscale_tail
.Lscale_main:
	vmovupd (%rsi, %rcx, 32), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rsi, %rcx, 32)
	inc %rcx
	cmp %rbx, %rcx
	jne .Lscale_main
.Lscale_tail:
	test %r9, %r9
	je .Lscale_done
	movsd (%rsi, %rbx, 32), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, (%rsi, %rbx, 32)
	cmp $1, %r9
	je .Lscale_done
	movsd 8(%rsi, %rbx, 32), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, 8(%rsi, %rbx, 32)
	cmp $2, %r9
	je .Lscale_done
	movsd 16(%rsi, %rbx, 32), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, 16(%rsi, %rbx, 32)
.Lscale_done:

	# ---- k loop ----
	xor %rcx, %rcx
	test %r15, %r15
	je .Lnext_i
.Lk_loop:
	# scalar = alpha * A[i][k]
	movsd (%rdi, %rcx, 8), %xmm3
	mulsd %xmm0, %xmm3
	vpbroadcastsd %ymm5, %xmm3

	# B_row = B + k * nj * 8
	mov %rcx, %rdx
	imul %r14, %rdx
	lea (%r11, %rdx, 8), %r8

	# Accumulate: C_row += scalar * B_row (vectorized, 4 doubles at a time)
	xor %rdx, %rdx
	test %rbx, %rbx
	je .Lacc_tail
.Lacc_main:
	vmovupd (%r8, %rdx, 32), %ymm4
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd (%rsi, %rdx, 32), %ymm4, %ymm4
	vmovupd %ymm4, (%rsi, %rdx, 32)
	inc %rdx
	cmp %rbx, %rdx
	jne .Lacc_main
.Lacc_tail:
	test %r9, %r9
	je .Lacc_next_k
	movsd (%r8, %rbx, 32), %xmm4
	mulsd %xmm3, %xmm4
	addsd %xmm4, (%rsi, %rbx, 32)
	cmp $1, %r9
	je .Lacc_next_k
	movsd 8(%r8, %rbx, 32), %xmm4
	mulsd %xmm3, %xmm4
	addsd %xmm4, 8(%rsi, %rbx, 32)
	cmp $2, %r9
	je .Lacc_next_k
	movsd 16(%r8, %rbx, 32), %xmm4
	mulsd %xmm3, %xmm4
	addsd %xmm4, 16(%rsi, %rbx, 32)
.Lacc_next_k:
	inc %rcx
	cmp %r15, %rcx
	jne .Lk_loop
.Lnext_i:
	inc %rax
	cmp %r13, %rax
	jne .Li_loop

.Ldone:
	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %r11
	pop %r10
	pop %r9
	pop %rbx
	pop %rbp
	ret
	.size gemm, .-gemm
