	.text
	.globl mm2
	.type mm2, @function

mm2:
	push rbp
	mov rbp, rsp
	sub rsp, 48

	# Save function arguments
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
	# stack: tmp, A, B, C, D
	mov [rbp-8], rdi
	mov [rbp-16], rsi
	mov [rbp-24], rdx
	mov [rbp-32], rcx
	movsd [rbp-40], xmm0
	movsd [rbp-48], xmm1

	push r12
	push r13
	push r14
	push r15
	push r11

	mov r12, [rbp+16]		# tmp
	mov r13, [rbp+24]		# A
	mov r14, [rbp+32]		# B
	mov r15, [rbp+40]		# C
	mov r11, [rbp+48]		# D

	# ========== Part 1: tmp = alpha * A * B ==========
	# tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
	mov r10, [rbp-8]		# ni
	mov r9, [rbp-16]		# nj
	mov r8, [rbp-24]		# nk
	movsd xmm0, [rbp-40]	# alpha

	xor rax, rax			# i = 0
.i1_loop:
	cmp rax, r10
	jge .part1_done

	# rsi = &A[i*nk]
	mov rdx, rax
	imul rdx, r8
	shl rdx, 3
	lea rsi, [r13 + rdx]

	xor rbx, rbx			# j = 0
.j1_loop:
	cmp rbx, r9
	jge .next_i1

	# rdi = &B[0*nj + j]
	mov rdx, rbx
	shl rdx, 3
	lea rdi, [r14 + rdx]

	# rdx = &tmp[i*nj + j]
	mov rdx, rax
	imul rdx, r9
	add rdx, rbx
	shl rdx, 3

	xorpd xmm1, xmm1		# acc = 0.0
	xor rcx, rcx			# k = 0
.k1_loop:
	cmp rcx, r8
	jge .k1_done

	movsd xmm2, [rsi]		# A[i*nk + k]
	mulsd xmm2, [rdi]		# * B[k*nj + j]
	mulsd xmm2, xmm0		# * alpha
	addsd xmm1, xmm2		# acc += ...

	add rsi, 8
	lea rdi, [rdi + r9*8]

	inc rcx
	jmp .k1_loop
.k1_done:
	movsd [rdx], xmm1		# tmp[i*nj+j] = acc

	inc rbx
	jmp .j1_loop
.next_i1:
	inc rax
	jmp .i1_loop
.part1_done:

	# ========== Part 2: D = beta * D + tmp * C ==========
	# D[i*nl+j] = beta * D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
	mov r10, [rbp-8]		# ni
	mov r9, [rbp-32]		# nl
	mov r8, [rbp-16]		# nj
	movsd xmm0, [rbp-48]	# beta

	xor rax, rax			# i = 0
.i2_loop:
	cmp rax, r10
	jge .part2_done

	# rsi = &tmp[i*nj]
	mov rdx, rax
	imul rdx, r8
	shl rdx, 3
	lea rsi, [r12 + rdx]

	xor rbx, rbx			# j = 0
.j2_loop:
	cmp rbx, r9
	jge .next_i2

	# rdi = &C[0*nl + j]
	mov rdx, rbx
	shl rdx, 3
	lea rdi, [r15 + rdx]

	# rdx = &D[i*nl + j]
	mov rdx, rax
	imul rdx, r9
	add rdx, rbx
	shl rdx, 3

	movsd xmm1, [rdx]		# D[i*nl+j]
	mulsd xmm1, xmm0		# * beta

	xor rcx, rcx			# k = 0
.k2_loop:
	cmp rcx, r8
	jge .k2_done

	movsd xmm2, [rsi]		# tmp[i*nj + k]
	mulsd xmm2, [rdi]		# * C[k*nl + j]
	addsd xmm1, xmm2		# D += ...

	add rsi, 8
	lea rdi, [rdi + r9*8]

	inc rcx
	jmp .k2_loop
.k2_done:
	movsd [rdx], xmm1		# D[i*nl+j] = result

	inc rbx
	jmp .j2_loop
.next_i2:
	inc rax
	jmp .i2_loop
.part2_done:

	# Epilogue
	pop r11
	pop r15
	pop r14
	pop r13
	pop r12
	leave
	ret

	.size mm2, .-mm2
