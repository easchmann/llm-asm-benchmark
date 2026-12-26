.globl mm3
.type mm3, @function
mm3:
	push %rbp
	mov %rsp, %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Part 1: E = A * B (ni x nk * nk x nj = ni x nj)
	mov 16(%rbp), %r10		# A
	mov 24(%rbp), %r11		# B
	
	xor %r12d, %r12d		# i = 0
.loop_e_i:
	cmp %rdi, %r12d
	jge .e_done
	
	xor %r13d, %r13d		# j = 0
.loop_e_j:
	cmp %rsi, %r13d
	jge .e_next_i
	
	xorpd %xmm0, %xmm0		# sum = 0
	xor %r14d, %r14d		# k = 0
.loop_e_k:
	cmp %rdx, %r14d
	jge .e_k_done
	
	mov %r12, %r15
	imul %rdx, %r15
	add %r14, %r15
	movsd (%r10,%r15,8), %xmm1
	
	mov %r14, %r15
	imul %rsi, %r15
	add %r13, %r15
	movsd (%r11,%r15,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %r14d
	jmp .loop_e_k
	
.e_k_done:
	mov %r12, %r15
	imul %rsi, %r15
	add %r13, %r15
	movsd %xmm0, (%r9,%r15,8)
	inc %r13d
	jmp .loop_e_j
	
.e_next_i:
	inc %r12d
	jmp .loop_e_i
	
.e_done:
	
	# Part 2: F = C * D (nj x nm * nm x nl = nj x nl)
	mov 40(%rbp), %r10		# C
	mov 48(%rbp), %r11		# D
	mov 32(%rbp), %r12		# F
	
	xor %r13d, %r13d		# i = 0
.loop_f_i:
	cmp %rsi, %r13d
	jge .f_done
	
	xor %r14d, %r14d		# j = 0
.loop_f_j:
	cmp %rcx, %r14d
	jge .f_next_i
	
	xorpd %xmm0, %xmm0
	xor %r15d, %r15d		# k = 0
.loop_f_k:
	cmp %r8, %r15d
	jge .f_k_done
	
	mov %r13, %rax
	imul %r8, %rax
	add %r15, %rax
	movsd (%r10,%rax,8), %xmm1
	
	mov %r15, %rax
	imul %rcx, %rax
	add %r14, %rax
	movsd (%r11,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %r15d
	jmp .loop_f_k
	
.f_k_done:
	mov %r13, %rax
	imul %rcx, %rax
	add %r14, %rax
	movsd %xmm0, (%r12,%rax,8)
	inc %r14d
	jmp .loop_f_j
	
.f_next_i:
	inc %r13d
	jmp .loop_f_i
	
.f_done:
	
	# Part 3: G = E * F (ni x nj * nj x nl = ni x nl)
	mov 56(%rbp), %r10		# G
	mov 32(%rbp), %r11		# F
	
	xor %r12d, %r12d		# i = 0
.loop_g_i:
	cmp %rdi, %r12d
	jge .g_done
	
	xor %r13d, %r13d		# j = 0
.loop_g_j:
	cmp %rcx, %r13d
	jge .g_next_i
	
	xorpd %xmm0, %xmm0
	xor %r14d, %r14d		# k = 0
.loop_g_k:
	cmp %rsi, %r14d
	jge .g_k_done
	
	mov %r12, %r15
	imul %rsi, %r15
	add %r14, %r15
	movsd (%r9,%r15,8), %xmm1
	
	mov %r14, %r15
	imul %rcx, %r15
	add %r13, %r15
	movsd (%r11,%r15,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %r14d
	jmp .loop_g_k
	
.g_k_done:
	mov %r12, %r15
	imul %rcx, %r15
	add %r13, %r15
	movsd %xmm0, (%r10,%r15,8)
	inc %r13d
	jmp .loop_g_j
	
.g_next_i:
	inc %r12d
	jmp .loop_g_i
	
.g_done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	ret
