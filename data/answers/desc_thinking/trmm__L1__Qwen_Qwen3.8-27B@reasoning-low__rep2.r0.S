	.globl trmm
	.text
	.type trmm, @function
trmm:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 16

	# Save alpha (arrives in xmm0)
	vmovsd [rsp], xmm0

	mov r12, rdi        # r12 = m
	mov r13, rsi        # r13 = n
	mov r14, rdx        # r14 = A
	mov r15, r8         # r15 = B

	xor r10, r10        # i = 0

.Louter:
	cmp r10, r12
	jge .Ldone

	xor r11, r11        # j = 0

.Ljloop:
	cmp r11, r13
	jge .Lnext_i

	# Can we process 4 columns at once?
	lea rbx, [r11 + 4]
	cmp rbx, r13
	jge .Lscalar_tail

	# ---- Vector path: columns j..j+3 ----
	# ymm0 = B[i][j..j+3]
	lea rbx, [r15 + r10*r13 + r11]
	vmovupd ymm0, [rbx]

	# k loop: k = i+1 .. m-1
	lea rcx, [r10 + 1]
	cmp rcx, r12
	jge .Lstore4

.Lkloop4:
	# a = A[k*m + i]
	lea rax, [r14 + rcx*r12 + r10]
	vmovsd xmm1, [rax]
	vbroadcastsd ymm1, xmm1

	# B[k*n + j .. j+3]
	lea rax, [r15 + rcx*r13 + r11]
	vmovupd ymm2, [rax]

	# ymm0 += a * B[k][j..j+3]
	vmulpd ymm3, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm3

	inc rcx
	cmp rcx, r12
	jl .Lkloop4

.Lstore4:
	# Multiply result by alpha and store
	vmovsd xmm1, [rsp]
	vbroadcastsd ymm1, xmm1
	vmulpd ymm0, ymm0, ymm1

	lea rbx, [r15 + r10*r13 + r11]
	vmovupd [rbx], ymm0

	add r11, 4
	jmp .Ljloop

.Lscalar_tail:
	# ---- Scalar path: one column at a time ----
	# xmm0 = B[i][j]
	lea rbx, [r15 + r10*r13 + r11]
	vmovsd xmm0, [rbx]

	lea rcx, [r10 + 1]
	cmp rcx, r12
	jge .Lstores

.Lkloops:
	# a = A[k*m + i]
	lea rax, [r14 + rcx*r12 + r10]
	vmovsd xmm1, [rax]

	# B[k*n + j]
	lea rax, [r15 + rcx*r13 + r11]
	vmovsd xmm2, [rax]

	# xmm0 += a * B[k][j]
	vmulpd xmm3, xmm1, xmm2
	vaddpd xmm0, xmm0, xmm3

	inc rcx
	cmp rcx, r12
	jl .Lkloops

.Lstores:
	vmovsd xmm1, [rsp]
	vmulpd xmm0, xmm0, xmm1
	lea rbx, [r15 + r10*r13 + r11]
	vmovsd [rbx], xmm0

	inc r11
	jmp .Ljloop

.Lnext_i:
	inc r10
	jmp .Louter

.Ldone:
	add rsp, 16
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	vzeroupper
	ret
	.size trmm, .-trmm
