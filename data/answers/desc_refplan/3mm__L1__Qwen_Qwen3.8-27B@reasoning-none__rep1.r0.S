	.globl mm3
	.type mm3, @function
	.section .note.GNU-stack, "", @progbits

mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, 104(%rsp)   # ni
	movq %rsi, 112(%rsp)   # nj
	movq %rdx, 120(%rsp)   # nk
	movq %rcx, 128(%rsp)   # nl
	movq %r8,  136(%rsp)   # nm

	# GEMM 1: E = A * B
	movq  56(%rsp), %r13   # Y_base = A
	movq  64(%rsp), %r11   # Z_base = B
	movq %r9, %r10          # X_base = E
	movq 104(%rsp), %rax   # rows = ni
	movq 120(%rsp), %rbp   # inner = nk
	movq 112(%rsp), %rcx   # cols = nj

	movq $0, %rbx
.L1_row:
	cmpq %rax, %rbx
	jge .L1_end

	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq %rbp, %rax
	imulq %rbx, %rax
	leaq (%r13, %rax, 8), %r15

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L1_zscl
	xorps %xmm0, %xmm0
.L1_zvl:
	vmovups %xmm0, (%r12)
	addq $16, %r12
	decq %rax
	jnz .L1_zvl
.L1_zscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L1_kstart
.L1_zsl:
	movl $0, (%r12)
	addq $8, %r12
	decq %rax
	jnz .L1_zsl
.L1_kstart:
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq $0, %r14
.L1_k:
	cmpq %rbp, %r14
	jge .L1_nrow

	movsd (%r15), %xmm0
	vshufpd $0x00, %xmm0, %xmm0, %xmm0
	addq $8, %r15

	movq %rcx, %rax
	imulq %r14, %rax
	leaq (%r11, %rax, 8), %r8

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L1_jscl
.L1_jvl:
	vmulpd %xmm0, (%r8), %xmm1
	vaddpd %xmm1, (%r12), %xmm1
	vmovups %xmm1, (%r12)
	addq $16, %r8
	addq $16, %r12
	decq %rax
	jnz .L1_jvl
.L1_jscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L1_knext
.L1_jsl:
	movsd (%r8), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%r12), %xmm1
	movsd %xmm1, (%r12)
	addq $8, %r8
	addq $8, %r12
	decq %rax
	jnz .L1_jsl
.L1_knext:
	incq %r14
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12
	jmp .L1_k

.L1_nrow:
	incq %rbx
	jmp .L1_row
.L1_end:

	# GEMM 2: F = C * D
	movq  72(%rsp), %r10   # X_base = F
	movq  80(%rsp), %r13   # Y_base = C
	movq  88(%rsp), %r11   # Z_base = D
	movq 112(%rsp), %rax   # rows = nj
	movq 136(%rsp), %rbp   # inner = nm
	movq 128(%rsp), %rcx   # cols = nl

	movq $0, %rbx
.L2_row:
	cmpq %rax, %rbx
	jge .L2_end

	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq %rbp, %rax
	imulq %rbx, %rax
	leaq (%r13, %rax, 8), %r15

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L2_zscl
	xorps %xmm0, %xmm0
.L2_zvl:
	vmovups %xmm0, (%r12)
	addq $16, %r12
	decq %rax
	jnz .L2_zvl
.L2_zscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L2_kstart
.L2_zsl:
	movl $0, (%r12)
	addq $8, %r12
	decq %rax
	jnz .L2_zsl
.L2_kstart:
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq $0, %r14
.L2_k:
	cmpq %rbp, %r14
	jge .L2_nrow

	movsd (%r15), %xmm0
	vshufpd $0x00, %xmm0, %xmm0, %xmm0
	addq $8, %r15

	movq %rcx, %rax
	imulq %r14, %rax
	leaq (%r11, %rax, 8), %r8

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L2_jscl
.L2_jvl:
	vmulpd %xmm0, (%r8), %xmm1
	vaddpd %xmm1, (%r12), %xmm1
	vmovups %xmm1, (%r12)
	addq $16, %r8
	addq $16, %r12
	decq %rax
	jnz .L2_jvl
.L2_jscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L2_knext
.L2_jsl:
	movsd (%r8), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%r12), %xmm1
	movsd %xmm1, (%r12)
	addq $8, %r8
	addq $8, %r12
	decq %rax
	jnz .L2_jsl
.L2_knext:
	incq %r14
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12
	jmp .L2_k

.L2_nrow:
	incq %rbx
	jmp .L2_row
.L2_end:

	# GEMM 3: G = E * F
	movq  96(%rsp), %r10   # X_base = G
	movq %r9, %r13          # Y_base = E
	movq  72(%rsp), %r11   # Z_base = F
	movq 104(%rsp), %rax   # rows = ni
	movq 112(%rsp), %rbp   # inner = nj
	movq 128(%rsp), %rcx   # cols = nl

	movq $0, %rbx
.L3_row:
	cmpq %rax, %rbx
	jge .L3_end

	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq %rbp, %rax
	imulq %rbx, %rax
	leaq (%r13, %rax, 8), %r15

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L3_zscl
	xorps %xmm0, %xmm0
.L3_zvl:
	vmovups %xmm0, (%r12)
	addq $16, %r12
	decq %rax
	jnz .L3_zvl
.L3_zscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L3_kstart
.L3_zsl:
	movl $0, (%r12)
	addq $8, %r12
	decq %rax
	jnz .L3_zsl
.L3_kstart:
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12

	movq $0, %r14
.L3_k:
	cmpq %rbp, %r14
	jge .L3_nrow

	movsd (%r15), %xmm0
	vshufpd $0x00, %xmm0, %xmm0, %xmm0
	addq $8, %r15

	movq %rcx, %rax
	imulq %r14, %rax
	leaq (%r11, %rax, 8), %r8

	movq %rcx, %rax
	shrq $1, %rax
	testq %rax, %rax
	jz .L3_jscl
.L3_jvl:
	vmulpd %xmm0, (%r8), %xmm1
	vaddpd %xmm1, (%r12), %xmm1
	vmovups %xmm1, (%r12)
	addq $16, %r8
	addq $16, %r12
	decq %rax
	jnz .L3_jvl
.L3_jscl:
	movq %rcx, %rax
	andq $1, %rax
	testq %rax, %rax
	jz .L3_knext
.L3_jsl:
	movsd (%r8), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%r12), %xmm1
	movsd %xmm1, (%r12)
	addq $8, %r8
	addq $8, %r12
	decq %rax
	jnz .L3_jsl
.L3_knext:
	incq %r14
	movq %rcx, %rax
	imulq %rbx, %rax
	leaq (%r10, %rax, 8), %r12
	jmp .L3_k

.L3_nrow:
	incq %rbx
	jmp .L3_row
.L3_end:

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	vzeroupper
	ret
