	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	#        [rsp+0]=A, [rsp+8]=B, [rsp+16]=F, [rsp+24]=C, [rsp+32]=D, [rsp+40]=G

	# Save stack args to callee-saved registers before modifying RSP
	mov (%rsp), %r15       # r15 = A
	mov 8(%rsp), %r14     # r14 = B
	mov 16(%rsp), %r13    # r13 = F
	mov 24(%rsp), %r12    # r12 = C
	mov 32(%rsp), %rbx    # rbx = D
	mov 40(%rsp), %r11    # r11 = G (caller-saved, use freely)

	push %rbp
	mov %rsp, %rbp
	sub $104, %rsp         # local space + alignment

	# Store all parameters in frame
	mov %rdi, -8(%rbp)    # ni
	mov %rsi, -16(%rbp)   # nj
	mov %rdx, -24(%rbp)   # nk
	mov %rcx, -32(%rbp)   # nl
	mov %r8,  -40(%rbp)   # nm
	mov %r9,  -48(%rbp)   # E
	mov %r15, -56(%rbp)   # A
	mov %r14, -64(%rbp)   # B
	mov %r13, -72(%rbp)   # F
	mov %r12, -80(%rbp)   # C
	mov %rbx, -88(%rbp)   # D
	mov %r11, -96(%rbp)   # G

	# ========== Phase 1: E = A * B ==========
	# A: ni x nk, B: nk x nj, E: ni x nj
	mov -16(%rbp), %r10    # nj
	shl $3, %r10           # r10 = nj * 8 (B column stride)

	xor %rax, %rax
.L1_outer:
	mov -8(%rbp), %r11
	cmp %rax, %r11
	jge .L1_done

	# rsi = &A[i][0]
	mov -24(%rbp), %r11    # nk
	imul %rax, %r11
	shl $3, %r11
	mov -56(%rbp), %rsi
	add %r11, %rsi

	# r9 = &E[i][0]
	mov -16(%rbp), %r11    # nj
	imul %rax, %r11
	shl $3, %r11
	mov -48(%rbp), %r9
	add %r11, %r9

	xor %rcx, %rcx
.L1_middle:
	mov -16(%rbp), %r11    # nj
	cmp %rcx, %r11
	jge .L1_mid_done

	# r8 = &B[0][j]
	mov -16(%rbp), %r11    # nj
	imul %rcx, %r11
	shl $3, %r11
	mov -64(%rbp), %r8
	add %r11, %r8

	xorpd %xmm0, %xmm0
	mov %rsi, %rdi
	mov -24(%rbp), %rdx    # nk
.L1_inner:
	test %rdx, %rdx
	jz .L1_i_done
	movsd (%rdi), %xmm1
	mulsd (%r8), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %r8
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
	mov -32(%rbp), %r10    # nl
	shl $3, %r10           # r10 = nl * 8 (D column stride)

	xor %rax, %rax
.L2_outer:
	mov -16(%rbp), %r11    # nj
	cmp %rax, %r11
	jge .L2_done

	# rsi = &C[i][0]
	mov -40(%rbp), %r11    # nm
	imul %rax, %r11
	shl $3, %r11
	mov -80(%rbp), %rsi
	add %r11, %rsi

	# r9 = &F[i][0]
	mov -32(%rbp), %r11    # nl
	imul %rax, %r11
	shl $3, %r11
	mov -72(%rbp), %r9
	add %r11, %r9

	xor %rcx, %rcx
.L2_middle:
	mov -32(%rbp), %r11    # nl
	cmp %rcx, %r11
	jge .L2_mid_done

	# r8 = &D[0][j]
	mov -32(%rbp), %r11    # nl
	imul %rcx, %r11
	shl $3, %r11
	mov -88(%rbp), %r8
	add %r11, %r8

	xorpd %xmm0, %xmm0
	mov %rsi, %rdi
	mov -40(%rbp), %rdx    # nm
.L2_inner:
	test %rdx, %rdx
	jz .L2_i_done
	movsd (%rdi), %xmm1
	mulsd (%r8), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %r8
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
	mov -32(%rbp), %r10    # nl
	shl $3, %r10           # r10 = nl * 8 (F column stride)

	xor %rax, %rax
.L3_outer:
	mov -8(%rbp), %r11     # ni
	cmp %rax, %r11
	jge .L3_done

	# rsi = &E[i][0]
	mov -16(%rbp), %r11    # nj
	imul %rax, %r11
	shl $3, %r11
	mov -48(%rbp), %rsi
	add %r11, %rsi

	# r9 = &G[i][0]
	mov -32(%rbp), %r11    # nl
	imul %rax, %r11
	shl $3, %r11
	mov -96(%rbp), %r9
	add %r11, %r9

	xor %rcx, %rcx
.L3_middle:
	mov -32(%rbp), %r11    # nl
	cmp %rcx, %r11
	jge .L3_mid_done

	# r8 = &F[0][j]
	mov -32(%rbp), %r11    # nl
	imul %rcx, %r11
	shl $3, %r11
	mov -72(%rbp), %r8
	add %r11, %r8

	xorpd %xmm0, %xmm0
	mov %rsi, %rdi
	mov -16(%rbp), %rdx    # nj
.L3_inner:
	test %rdx, %rdx
	jz .L3_i_done
	movsd (%rdi), %xmm1
	mulsd (%r8), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %r8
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

	# Restore callee-saved registers
	mov -56(%rbp), %r15
	mov -64(%rbp), %r14
	mov -72(%rbp), %r13
	mov -80(%rbp), %r12
	mov -88(%rbp), %rbx

	leave
	ret

	.size mm3, .-mm3
