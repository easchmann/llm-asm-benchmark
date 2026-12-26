	.text
	.globl bicg
	.type bicg, @function

bicg:
	push %rbp
	mov %rsp, %rbp
	push %r12
	
	# rdi = m, rsi = n
	# rdx = A, rcx = s, r8 = q, r9 = p
	# [rsp+16] = r
	
	mov 16(%rsp), %r10    # r10 = r
	
	# First part: s = A^T * r
	xor %r11, %r11        # r11 = j
.L_s_loop:
	cmp %rdi, %r11
	jge .L_s_done
	
	vxorpd %xmm0, %xmm0, %xmm0
	xor %rax, %rax        # rax = i
	
.L_s_inner:
	cmp %rsi, %rax
	jge .L_s_inner_done
	
	mov %rax, %r12
	imul %rdi, %r12
	add %r11, %r12
	
	vmovsd (%rdx,%r12,8), %xmm1
	vmovsd (%r10,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	
	inc %rax
	jmp .L_s_inner
	
.L_s_inner_done:
	vmovsd %xmm0, (%rcx,%r11,8)
	inc %r11
	jmp .L_s_loop
	
.L_s_done:
	xor %r11, %r11        # r11 = i
	
.L_q_loop:
	cmp %rsi, %r11
	jge .L_q_done
	
	vxorpd %xmm0, %xmm0, %xmm0
	xor %rax, %rax        # rax = j
	
.L_q_inner:
	cmp %rdi, %rax
	jge .L_q_inner_done
	
	mov %r11, %r12
	imul %rdi, %r12
	add %rax, %r12
	
	vmovsd (%rdx,%r12,8), %xmm1
	vmovsd (%r9,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	
	inc %rax
	jmp .L_q_inner
	
.L_q_inner_done:
	vmovsd %xmm0, (%r8,%r11,8)
	inc %r11
	jmp .L_q_loop
	
.L_q_done:
	pop %r12
	pop %rbp
	ret
