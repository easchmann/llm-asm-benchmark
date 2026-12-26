	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbp
	movq  %rsp, %rbp
	subq  $32, %rsp

	movq %rdi, %r10    # ni
	movq %rsi, %r11    # nj
	movq %rdx, %r13    # nk
	movq %rcx, %r12    # nl
	movq %r8,  %r14    # nm
	movq %r9,  %rdi    # E
	movq 8(%rbp),  %r8    # A
	movq 16(%rbp), %r9    # B
	movq 24(%rbp), %rbx   # F
	movq 32(%rbp), %rcx   # C
	movq 40(%rbp), %rdx   # D
	movq 48(%rbp), %rsi   # G

	# Step 1: E = A*B
	movq $0, %rax
.L1_i:
	cmpq %r10, %rax
	jge .L1_end
	movq $0, %r15
.L1_j:
	cmpq %r11, %r15
	jge .L1_next
	pxor %xmm0, %xmm0
	movq $0, %r14
.L1_k:
	cmpq %r13, %r14
	jge .L1_store
	movq %rax, %r12
	imulq %r13, %r12
	addq %r14, %r12
	shlq $3, %r12
	movsd (%r8,%r12), %xmm1
	movq %r14, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%r9,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r14
	jmp .L1_k
.L1_store:
	movq %rax, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rdi,%r12)
	incq %r15
	jmp .L1_j
.L1_next:
	incq %rax
	jmp .L1_i
.L1_end:

	# Step 2: F = C*D
	movq $0, %rax
.L2_i:
	cmpq %r11, %rax
	jge .L2_end
	movq $0, %r15
.L2_j:
	cmpq %r12, %r15
	jge .L2_next
	pxor %xmm0, %xmm0
	movq $0, %r13
.L2_k:
	cmpq %r14, %r13
	jge .L2_store
	movq %rax, %r12
	imulq %r14, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rcx,%r12), %xmm1
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rdx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L2_k
.L2_store:
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rbx,%r12)
	incq %r15
	jmp .L2_j
.L2_next:
	incq %rax
	jmp .L2_i
.L2_end:

	# Step 3: G = E*F
	movq $0, %rax
.L3_i:
	cmpq %r10, %rax
	jge .L3_end
	movq $0, %r15
.L3_j:
	cmpq %r12, %r15
	jge .L3_next
	pxor %xmm0, %xmm0
	movq $0, %r13
.L3_k:
	cmpq %r11, %r13
	jge .L3_store
	movq %rax, %r12
	imulq %r11, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rdi,%r12), %xmm1
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rbx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L3_k
.L3_store:
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rsi,%r12)
	incq %r15
	jmp .L3_j
.L3_next:
	incq %rax
	jmp .L3_i
.L3_end:

	leave
	ret
