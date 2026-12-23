	.text
	.globl mm3
	.type mm3, @function

mm3:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r10
	push %r9
	push %r8

	# Save arguments to local variables
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# [rbp+8]=A, [rbp+16]=B, [rbp+24]=F, [rbp+32]=C, [rbp+40]=D, [rbp+48]=G
	movq %rdi, -8(%rbp)
	movq %rsi, -16(%rbp)
	movq %rdx, -24(%rbp)
	movq %rcx, -32(%rbp)
	movq %r8,  -40(%rbp)
	movq %r9,  -48(%rbp)
	movq 8(%rbp),  -56(%rbp)
	movq 16(%rbp), -64(%rbp)
	movq 24(%rbp), -72(%rbp)
	movq 32(%rbp), -80(%rbp)
	movq 40(%rbp), -88(%rbp)
	movq 48(%rbp), -96(%rbp)

	# ========== Phase 1: E = A * B ==========
	# A: ni x nk, B: nk x nj, E: ni x nj
	movq -8(%rbp), %rbx      # ni
	movq -16(%rbp), %r12     # nj
	movq -24(%rbp), %r13     # nk
	movq -48(%rbp), %r14     # E
	movq -56(%rbp), %r15     # A
	movq -64(%rbp), %r11     # B
	mov %r12, %r10
	shl $3, %r10            # r10 = nj*8 (B column stride)

	xor %rax, %rax
.L1_outer:
	cmp %rbx, %rax
	jge .L1_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &A[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &E[i][0]
	xor %rcx, %rcx
.L1_middle:
	cmp %r12, %rcx
	jge .L1_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &B[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L1_inner:
	test %rdx, %rdx
	jz .L1_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L1_inner
.L1_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L1_middle
.L1_mid_done:
	inc %rax
	jmp .L1_outer
.L1_done:

	# ========== Phase 2: F = C * D ==========
	# C: nj x nm, D: nm x nl, F: nj x nl
	movq -16(%rbp), %rbx     # nj
	movq -32(%rbp), %r12     # nl
	movq -40(%rbp), %r13     # nm
	movq -72(%rbp), %r14     # F
	movq -80(%rbp), %r15     # C
	movq -88(%rbp), %r11     # D
	mov %r12, %r10
	shl $3, %r10            # r10 = nl*8 (D column stride)

	xor %rax, %rax
.L2_outer:
	cmp %rbx, %rax
	jge .L2_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &C[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &F[i][0]
	xor %rcx, %rcx
.L2_middle:
	cmp %r12, %rcx
	jge .L2_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &D[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L2_inner:
	test %rdx, %rdx
	jz .L2_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L2_inner
.L2_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L2_middle
.L2_mid_done:
	inc %rax
	jmp .L2_outer
.L2_done:

	# ========== Phase 3: G = E * F ==========
	# E: ni x nj, F: nj x nl, G: ni x nl
	movq -8(%rbp), %rbx      # ni
	movq -32(%rbp), %r12     # nl
	movq -16(%rbp), %r13     # nj
	movq -96(%rbp), %r14     # G
	movq -48(%rbp), %r15     # E
	movq -72(%rbp), %r11     # F
	mov %r12, %r10
	shl $3, %r10            # r10 = nl*8 (F column stride)

	xor %rax, %rax
.L3_outer:
	cmp %rbx, %rax
	jge .L3_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &E[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &G[i][0]
	xor %rcx, %rcx
.L3_middle:
	cmp %r12, %rcx
	jge .L3_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &F[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L3_inner:
	test %rdx, %rdx
	jz .L3_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L3_inner
.L3_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L3_middle
.L3_mid_done:
	inc %rax
	jmp .L3_outer
.L3_done:

	# Epilogue
	pop %r8
	pop %r9
	pop %r10
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size mm3, .-mm3
