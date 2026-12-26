.code64
.globl mm2
.text
.type mm2, @function

mm2:
	push rbp
	mov rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 96

	# Save all parameters to local variables
	# [rbp-48]  = ni
	# [rbp-56]  = nj
	# [rbp-64]  = nk
	# [rbp-72]  = nl
	# [rbp-80]  = alpha
	# [rbp-88]  = beta
	# [rbp-96]  = tmp
	# [rbp-104] = A
	# [rbp-112] = B
	# [rbp-120] = C
	# [rbp-128] = D
	mov  [rbp-48],  rdi
	mov  [rbp-56],  rsi
	mov  [rbp-64],  rdx
	mov  [rbp-72],  rcx
	movsd [rbp-80], xmm0
	movsd [rbp-88], xmm1
	mov  [rbp-96],  r8
	mov  [rbp-104], r9
	mov  [rbp-112], [rbp+16]
	mov  [rbp-120], [rbp+24]
	mov  [rbp-128], [rbp+32]

	# =============================================================
	# STEP 1: tmp = A * B
	# A: ni x nk, B: nk x nj, tmp: ni x nj
	# tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# =============================================================
	mov r14, [rbp-48]        # r14 = ni
	mov r15, [rbp-56]        # r15 = nj
	mov r13, [rbp-64]        # r13 = nk
	mov rax, [rbp-104]       # rax = A
	mov rbx, [rbp-112]       # rbx = B
	mov rcx, [rbp-96]        # rcx = tmp
	mov r12, r13
	sal r12, 3               # r12 = nk * 8
	mov rdi, r15
	sal rdi, 3               # rdi = nj * 8

	xor r8, r8               # i = 0
.Li1:
	cmp r8, r14
	jge .Li1_end
	# r9 = &A[i][0] = A + i * nk * 8
	mov r9, r8
	imul r9, r12
	lea r9, [rax, r9]

	xor r10, r10             # j = 0
.Lj1:
	cmp r10, r15
	jge .Lj1_end
	# rsi = &B[0][j] = B + j * 8
	lea rsi, [rbx, r10*8]

	# Inner k loop: accumulate dot product
	xorpd xmm0, xmm0         # sum = 0.0
	mov rdx, r9              # rdx = A element pointer
	xor r11, r11             # r11 = k = 0
	.Lk1:
	cmp r11, r13
	jge .Lk1_end
	movsd xmm1, [rdx]        # xmm1 = A[i][k]
	mulsd xmm1, [rsi]        # xmm1 = A[i][k] * B[k][j]
	addsd xmm0, xmm1         # sum += A[i][k] * B[k][j]
	add rdx, 8               # next A element
	add rsi, rdi             # next B element (stride = nj*8)
	inc r11
	jmp .Lk1
	.Lk1_end:

	# Store tmp[i][j] = sum
	# addr = tmp + i * nj * 8 + j * 8
	mov r9, r8
	imul r9, rdi
	lea r9, [rcx, r9]
	movsd [r9 + r10*8], xmm0

	inc r10
	jmp .Lj1
	.Lj1_end:

	inc r8
	jmp .Li1
	.Li1_end:

	# =============================================================
	# STEP 2: D = alpha * (tmp * C) + beta * D
	# D: ni x nl, tmp: ni x nj, C: nj x nl
	# D[i][l] = alpha * (sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]) + beta * D[i][l]
	# =============================================================
	mov r14, [rbp-48]        # r14 = ni
	mov r15, [rbp-56]        # r15 = nj
	mov r13, [rbp-72]        # r13 = nl
	mov rcx, [rbp-96]        # rcx = tmp
	mov rbx, [rbp-120]       # rbx = C
	mov rax, [rbp-128]       # rax = D
	movsd xmm2, [rbp-80]     # xmm2 = alpha
	movsd xmm3, [rbp-88]     # xmm3 = beta
	mov r12, r15
	sal r12, 3               # r12 = nj * 8
	mov rdi, r13
	sal rdi, 3               # rdi = nl * 8

	xor r8, r8               # i = 0
.Li2:
	cmp r8, r14
	jge .Li2_end
	# r11 = &D[i][0] = D + i * nl * 8
	mov r11, r8
	imul r11, rdi
	lea r11, [rax, r11]

	xor r10, r10             # l = 0
.Lj2:
	cmp r10, r13
	jge .Lj2_end

	# r9 = &tmp[i][0] = tmp + i * nj * 8
	mov r9, r8
	imul r9, r12
	lea r9, [rcx, r9]
	# rdx = &C[0][l] = C + l * 8
	lea rdx, [rbx, r10*8]

	# Inner j loop: accumulate dot product
	xorpd xmm0, xmm0         # sum = 0.0
	xor rsi, rsi             # j = 0
	.Lk2:
	cmp rsi, r15
	jge .Lk2_end
	movsd xmm1, [r9]         # xmm1 = tmp[i][j]
	mulsd xmm1, [rdx]        # xmm1 = tmp[i][j] * C[j][l]
	addsd xmm0, xmm1         # sum += tmp[i][j] * C[j][l]
	add r9, 8               # next tmp element
	add rdx, rdi             # next C element (stride = nl*8)
	inc rsi
	jmp .Lk2
	.Lk2_end:

	# D[i][l] = alpha * sum + beta * D[i][l]
	movsd xmm1, [r11]        # xmm1 = D[i][l] (current)
	mulsd xmm0, xmm2         # xmm0 = alpha * sum
	mulsd xmm1, xmm3         # xmm1 = beta * D[i][l]
	addsd xmm0, xmm1         # xmm0 = alpha * sum + beta * D[i][l]
	movsd [r11], xmm0        # store D[i][l]

	add r11, 8               # next D element in row
	inc r10
	jmp .Lj2
	.Lj2_end:

	inc r8
	jmp .Li2
	.Li2_end:

	# Epilogue: restore callee-saved registers and return
	add rsp, 96
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret

	.size mm2, .-mm2
