	.globl gesummv
	.type gesummv, @function

gesummv:
	push   rbp
	push   rbx
	push   r12
	push   r13
	push   r14
	push   r15

	# On entry: rdi=n, rsd1=alpha, rsd2=beta, rdx=A, rcx=B, r8=tmp, r9=x
	# y is at [rsp+56] (accounting for 6 pushed registers + return address + 8 offset)
	mov    r14, [rsp+56]    # r14 = y
	mov    r12, rdi         # r12 = n
	movsd  xmm4, rsd1       # xmm4 = alpha
	movsd  xmm5, rsd2       # xmm5 = beta
	# rdx = A, rcx = B, r8 = tmp, r9 = x

	# ---- Step 1: tmp = A * x ----
	xor    rbx, rbx         # i = 0
	jmp    .row1_end
.row1:
	mov    rax, rbx         # rax = i
	imul   rax, r12         # rax = i * n
	lea    rax, [rdx + rax*8]  # rax = &A[i*n]
	mov    rsi, r9          # rsi = x
	xorpd  xmm0, xmm0       # acc = 0
	mov    r13, r12
.dot1:
	movsd  xmm1, [rax]
	mulsd  xmm1, [rsi]
	addsd  xmm0, xmm1
	add    rax, 8
	add    rsi, 8
	dec    r13
	jnz    .dot1
	movsd  [r8 + rbx*8], xmm0  # tmp[i] = acc
	inc    rbx
	cmp    rbx, r12
.row1_end:
	jl     .row1

	# ---- Step 2: y = B * x ----
	xor    rbx, rbx         # i = 0
	jmp    .row2_end
.row2:
	mov    rax, rbx
	imul   rax, r12         # rax = i * n
	lea    rax, [rcx + rax*8]  # rax = &B[i*n]
	mov    rsi, r9          # rsi = x
	xorpd  xmm0, xmm0       # acc = 0
	mov    r13, r12
.dot2:
	movsd  xmm1, [rax]
	mulsd  xmm1, [rsi]
	addsd  xmm0, xmm1
	add    rax, 8
	add    rsi, 8
	dec    r13
	jnz    .dot2
	movsd  [r14 + rbx*8], xmm0  # y[i] = (B*x)[i]
	inc    rbx
	cmp    rbx, r12
.row2_end:
	jl     .row2

	# ---- Step 3: y[i] = alpha * tmp[i] + beta * y[i] ----
	xor    rbx, rbx
	jmp    .scale_end
.scale:
	movsd  xmm0, [r8 + rbx*8]    # tmp[i]
	mulsd  xmm0, xmm4             # alpha * tmp[i]
	movsd  xmm1, [r14 + rbx*8]   # y[i] (currently Bx[i])
	mulsd  xmm1, xmm5             # beta * y[i]
	addsd  xmm0, xmm1
	movsd  [r14 + rbx*8], xmm0
	inc    rbx
	cmp    rbx, r12
.scale_end:
	jl     .scale

	# ---- Epilogue ----
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbx
	pop    rbp
	ret

	.size gesummv, .-gesummv
