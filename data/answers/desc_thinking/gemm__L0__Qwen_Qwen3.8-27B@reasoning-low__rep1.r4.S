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
	and $3, %rax
	mov %rax, %r9       # r9 = nj % 4
	shr $2, %rax
	mov %rax, %rbx      # rbx = nj / 4

	# ymm2 = broadcast of beta
	vbroadcastsd %xmm1, %ymm2

	# i loop (rax = 0 .. ni-1)
	xor %rax, %rax
	test %r13, %r13
	je .Ldone

.Li_loop:
	# C_row_base = C + i * nj * 8
	mov %rax, %rcx
	imul %r14, %rcx
	lea (%r12, %rcx, 8), %r8    # r8 = C_row_base

	# A_row_base = A + i * nk * 8
	mov %rax, %rcx
	imul %r15, %rcx
	lea (%r10, %rcx, 8), %rsi   # rsi = A_row_base

	# --- Scale C row by beta ---
	mov %r8, %rdx                # rdx = C_row pointer (for scaling)
	mov %rbx, %rcx              # rcx = nj/4 (counter)
	test %rcx, %rcx
	je .Lscale_tail
.Lscale_main:
	vmovupd (%rdx), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rdx)
	add $32, %rdx
	dec %rcx
	jne .Lscale_main
.Lscale_tail:
	test %r9, %r9
	je .Lscale_done
	movsd (%rdx), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, (%rdx)
	cmp $1, %r9
	je .Lscale_done
	movsd 8(%rdx), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, 8(%rdx)
	cmp $2, %r9
	je .Lscale_done
	movsd 16(%rdx), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, 16(%rdx)
.Lscale_done:

	# k loop (rcx = 0 .. nk-1)
	xor %rcx, %rcx
	test %r15, %r15
	je .Lnext_i

.Lk_loop:
	# scalar = alpha * A[i][k]
	movsd (%rsi, %rcx, 8), %xmm3
	mulsd %xmm0, %xmm3
	vbroadcastsd %xmm3, %ymm5    # ymm5 = [scalar, scalar, scalar, scalar]

	# B_row = B + k * nj * 8
	mov %rcx, %rdx
	imul %r14, %rdx
	lea (%r11, %rdx, 8), %rdi   # rdi = B_row

	# C_row += scalar * B_row (4-wide main)
	# Use rax as C_row working pointer, reset from r8 each k iteration
	mov %r8, %rax               # rax = C_row (reset each k iteration)
	mov %rbx, %rdx              # rdx = nj/4 (counter)
	test %rdx, %rdx
	je .Lacc_tail
.Lacc_main:
	vmovupd (%rdi), %ymm4
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd (%rax), %ymm4, %ymm4
	vmovupd %ymm4, (%rax)
	add $32, %rax
	add $32, %rdi
	dec %rdx
	jne .Lacc_main
.Lacc_tail:
	test %r9, %r9
	je .Lacc_done
	movsd (%rdi), %xmm4
	mulsd %xmm3, %xmm4
	movsd (%rax), %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, (%rax)
	cmp $1, %r9
	je .Lacc_done
	movsd 8(%rdi), %xmm4
	mulsd %xmm3, %xmm4
	movsd 8(%rax), %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, 8(%rax)
	cmp $2, %r9
	je .Lacc_done
	movsd 16(%rdi), %xmm4
	mulsd %xmm3, %xmm4
	movsd 16(%rax), %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, 16(%rax)
.Lacc_done:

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
