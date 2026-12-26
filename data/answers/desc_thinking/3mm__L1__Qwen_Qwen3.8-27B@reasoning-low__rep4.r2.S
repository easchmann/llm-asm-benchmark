	.text
	.p2align 4
	.globl mm3
	.type mm3, @function
	.section .note.GNU-stack,"",@progbits

mm3:
	push %rbp
	mov %rsp, %rbp
	sub $128, %rsp

	# Save all 12 arguments to local variables
	mov %rdi, -8(%rbp)       # ni
	mov %rsi, -16(%rbp)      # nj
	mov %rdx, -24(%rbp)      # nk
	mov %rcx, -32(%rbp)      # nl
	mov %r8,  -40(%rbp)      # nm
	mov %r9,  -48(%rbp)      # E
	mov 8(%rbp), %rax
	mov %rax, -56(%rbp)      # A
	mov 16(%rbp), %rax
	mov %rax, -64(%rbp)      # B
	mov 24(%rbp), %rax
	mov %rax, -72(%rbp)      # F
	mov 32(%rbp), %rax
	mov %rax, -80(%rbp)      # C
	mov 40(%rbp), %rax
	mov %rax, -88(%rbp)      # D
	mov 48(%rbp), %rax
	mov %rax, -96(%rbp)      # G

	# Precompute row strides (in bytes)
	mov -24(%rbp), %rax       # nk
	shl $3, %rax
	mov %rax, -104(%rbp)     # stride_A = nk*8

	mov -16(%rbp), %rax       # nj
	shl $3, %rax
	mov %rax, -112(%rbp)     # stride_B = stride_E = nj*8

	mov -40(%rbp), %rax       # nm
	shl $3, %rax
	mov %rax, -120(%rbp)     # stride_C = nm*8

	mov -32(%rbp), %rax       # nl
	shl $3, %rax
	mov %rax, -128(%rbp)     # stride_D = stride_F = nl*8

	# ================================================================
	# MM1: E = A * B   (ni x nk) * (nk x nj) = ni x nj
	# ================================================================
	mov -8(%rbp), %r12        # r12 = ni (M)
	mov -24(%rbp), %r13       # r13 = nk (K)
	mov -16(%rbp), %r14       # r14 = nj (N)
	mov -56(%rbp), %r15       # r15 = A
	mov -64(%rbp), %rdi       # rdi = B
	mov -48(%rbp), %rsi       # rsi = E (output)

	mov %r15, %rdx            # rdx -> A[0][0]
	mov %rsi, %r8             # r8   -> E[0][0]
	mov -112(%rbp), %r9       # r9   = stride_B

	xor %eax, %eax            # i = 0
.Lmm1_i:
	cmp %r12d, %eax
	jge .Lmm1_done

	xor %ebx, %ebx            # j = 0
.Lmm1_j:
	cmp %r14d, %ebx
	jge .Lmm1_jrem

	mov %r14d, %ecx
	sub %ebx, %ecx
	cmp $4, %ecx
	jl .Lmm1_jrem

	# --- 4-wide vectorized inner loop ---
	vxorpd %ymm0, %ymm0, %ymm0
	mov %rbx, %r11
	add %rdi, %r11            # r11 = B[0] + j
	xor %ecx, %ecx            # k = 0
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
	mov %rbx, %r11
	add %rdi, %r11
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

	# ================================================================
	# MM2: F = C * D   (nj x nm) * (nm x nl) = nj x nl
	# ================================================================
	mov -16(%rbp), %r12       # r12 = nj (M)
	mov -40(%rbp), %r13       # r13 = nm (K)
	mov -32(%rbp), %r14       # r14 = nl (N)
	mov -80(%rbp), %r15       # r15 = C
	mov -88(%rbp), %rdi       # rdi = D
	mov -72(%rbp), %rsi       # rsi = F (output)

	mov %r15, %rdx            # rdx -> C[0][0]
	mov %rsi, %r8             # r8   -> F[0][0]
	mov -128(%rbp), %r9       # r9   = stride_D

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
	mov %rbx, %r11
	add %rdi, %r11            # r11 = D[0] + j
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
	mov %rbx, %r11
	add %rdi, %r11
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

	# ================================================================
	# MM3: G = E * F   (ni x nj) * (nj x nl) = ni x nl
	# ================================================================
	mov -8(%rbp), %r12        # r12 = ni (M)
	mov -16(%rbp), %r13       # r13 = nj (K)
	mov -32(%rbp), %r14       # r14 = nl (N)
	mov -48(%rbp), %r15       # r15 = E
	mov -72(%rbp), %rdi       # rdi = F
	mov -96(%rbp), %rsi       # rsi = G (output)

	mov %r15, %rdx            # rdx -> E[0][0]
	mov %rsi, %r8             # r8   -> G[0][0]
	mov -128(%rbp), %r9       # r9   = stride_F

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
	mov %rbx, %r11
	add %rdi, %r11            # r11 = F[0] + j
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
	mov %rbx, %r11
	add %rdi, %r11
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
	mov -112(%rbp), %rax      # stride_E = nj*8
	add %rax, %rdx
	mov -128(%rbp), %rax      # stride_F = nl*8
	add %rax, %r8
	inc %eax
	jmp .Lmm3_i
.Lmm3_done:

	# Epilogue
	leave
	ret

	.size mm3, .-mm3
