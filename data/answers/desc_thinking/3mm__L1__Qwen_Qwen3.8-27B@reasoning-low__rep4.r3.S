	.text
	.p2align 4
	.globl mm3
	.type mm3, @function
	.section .note.GNU-stack,"",@progbits

mm3:
	push %rbp
	mov %rsp, %rbp
	sub $128, %rsp

	# System V ABI:
	# %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
	# 16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G

	mov %rdi, -8(%rbp)
	mov %rsi, -16(%rbp)
	mov %rdx, -24(%rbp)
	mov %rcx, -32(%rbp)
	mov %r8,  -40(%rbp)
	mov %r9,  -48(%rbp)
	mov 16(%rbp), %rax
	mov %rax, -56(%rbp)
	mov 24(%rbp), %rax
	mov %rax, -64(%rbp)
	mov 32(%rbp), %rax
	mov %rax, -72(%rbp)
	mov 40(%rbp), %rax
	mov %rax, -80(%rbp)
	mov 48(%rbp), %rax
	mov %rax, -88(%rbp)
	mov 56(%rbp), %rax
	mov %rax, -96(%rbp)

	# Strides in bytes
	mov -24(%rbp), %rax
	shl $3, %rax
	mov %rax, -104(%rbp)
	mov -16(%rbp), %rax
	shl $3, %rax
	mov %rax, -112(%rbp)
	mov -40(%rbp), %rax
	shl $3, %rax
	mov %rax, -120(%rbp)
	mov -32(%rbp), %rax
	shl $3, %rax
	mov %rax, -128(%rbp)

	# ============ MM1: E = A*B  (ni x nk) * (nk x nj) = ni x nj ============
	mov -8(%rbp), %r12
	mov -24(%rbp), %r13
	mov -16(%rbp), %r14
	mov -56(%rbp), %r15
	mov -64(%rbp), %rdi
	mov -48(%rbp), %rsi
	mov %r15, %rdx
	mov %rsi, %r8
	mov -112(%rbp), %r9

	xor %eax, %eax
.Lmm1_i:
	cmp %r12d, %eax
	jge .Lmm1_done
	xor %ebx, %ebx
.Lmm1_j:
	cmp %r14d, %ebx
	jge .Lmm1_jrem
	mov %r14d, %ecx
	sub %ebx, %ecx
	cmp $4, %ecx
	jl .Lmm1_jrem

	vxorpd %ymm0, %ymm0, %ymm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm1_k:
	cmp %r13d, %ecx
	jge .Lmm1_ken
	movsd (%rdx,%rcx,8), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd (%r11), %ymm1, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm1_k
.Lmm1_ken:
	vmovupd %ymm0, (%r8,%rbx,8)
	add $4, %ebx
	jmp .Lmm1_j
.Lmm1_jrem:
	cmp %r14d, %ebx
	jge .Lmm1_inext
	vxorpd %xmm0, %xmm0, %xmm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm1_kr:
	cmp %r13d, %ecx
	jge .Lmm1_kren
	movsd (%rdx,%rcx,8), %xmm1
	movsd (%r11), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm1_kr
.Lmm1_kren:
	movsd %xmm0, (%r8,%rbx,8)
	inc %ebx
	jmp .Lmm1_jrem
.Lmm1_inext:
	mov -104(%rbp), %rax
	add %rax, %rdx
	mov -112(%rbp), %rax
	add %rax, %r8
	inc %eax
	jmp .Lmm1_i
.Lmm1_done:

	# ============ MM2: F = C*D  (nj x nm) * (nm x nl) = nj x nl ============
	mov -16(%rbp), %r12
	mov -40(%rbp), %r13
	mov -32(%rbp), %r14
	mov -80(%rbp), %r15
	mov -88(%rbp), %rdi
	mov -72(%rbp), %rsi
	mov %r15, %rdx
	mov %rsi, %r8
	mov -128(%rbp), %r9

	xor %eax, %eax
.Lmm2_i:
	cmp %r12d, %eax
	jge .Lmm2_done
	xor %ebx, %ebx
.Lmm2_j:
	cmp %r14d, %ebx
	jge .Lmm2_jrem
	mov %r14d, %ecx
	sub %ebx, %ecx
	cmp $4, %ecx
	jl .Lmm2_jrem

	vxorpd %ymm0, %ymm0, %ymm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm2_k:
	cmp %r13d, %ecx
	jge .Lmm2_ken
	movsd (%rdx,%rcx,8), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd (%r11), %ymm1, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm2_k
.Lmm2_ken:
	vmovupd %ymm0, (%r8,%rbx,8)
	add $4, %ebx
	jmp .Lmm2_j
.Lmm2_jrem:
	cmp %r14d, %ebx
	jge .Lmm2_inext
	vxorpd %xmm0, %xmm0, %xmm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm2_kr:
	cmp %r13d, %ecx
	jge .Lmm2_kren
	movsd (%rdx,%rcx,8), %xmm1
	movsd (%r11), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm2_kr
.Lmm2_kren:
	movsd %xmm0, (%r8,%rbx,8)
	inc %ebx
	jmp .Lmm2_jrem
.Lmm2_inext:
	mov -120(%rbp), %rax
	add %rax, %rdx
	mov -128(%rbp), %rax
	add %rax, %r8
	inc %eax
	jmp .Lmm2_i
.Lmm2_done:

	# ============ MM3: G = E*F  (ni x nj) * (nj x nl) = ni x nl ============
	mov -8(%rbp), %r12
	mov -16(%rbp), %r13
	mov -32(%rbp), %r14
	mov -48(%rbp), %r15
	mov -72(%rbp), %rdi
	mov -96(%rbp), %rsi
	mov %r15, %rdx
	mov %rsi, %r8
	mov -128(%rbp), %r9

	xor %eax, %eax
.Lmm3_i:
	cmp %r12d, %eax
	jge .Lmm3_done
	xor %ebx, %ebx
.Lmm3_j:
	cmp %r14d, %ebx
	jge .Lmm3_jrem
	mov %r14d, %ecx
	sub %ebx, %ecx
	cmp $4, %ecx
	jl .Lmm3_jrem

	vxorpd %ymm0, %ymm0, %ymm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm3_k:
	cmp %r13d, %ecx
	jge .Lmm3_ken
	movsd (%rdx,%rcx,8), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd (%r11), %ymm1, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm3_k
.Lmm3_ken:
	vmovupd %ymm0, (%r8,%rbx,8)
	add $4, %ebx
	jmp .Lmm3_j
.Lmm3_jrem:
	cmp %r14d, %ebx
	jge .Lmm3_inext
	vxorpd %xmm0, %xmm0, %xmm0
	lea (%rdi,%rbx,8), %r11
	xor %ecx, %ecx
.Lmm3_kr:
	cmp %r13d, %ecx
	jge .Lmm3_kren
	movsd (%rdx,%rcx,8), %xmm1
	movsd (%r11), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	add %r9, %r11
	inc %ecx
	jmp .Lmm3_kr
.Lmm3_kren:
	movsd %xmm0, (%r8,%rbx,8)
	inc %ebx
	jmp .Lmm3_jrem
.Lmm3_inext:
	mov -112(%rbp), %rax
	add %rax, %rdx
	mov -128(%rbp), %rax
	add %rax, %r8
	inc %eax
	jmp .Lmm3_i
.Lmm3_done:

	leave
	ret
	.size mm3, .-mm3
