	.text
	.globl mm3
	.p2align 4
	.type mm3, @function
mm3:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r10

	subq $16, %rsp
	# Stack layout:
	# rsp+0:  padding
	# rsp+16: ni
	# rsp+24: nj
	# rsp+32: nk
	# rsp+40: nl
	# rsp+48: nm
	# rsp+56: E
	# rsp+64: A
	# rsp+72: B
	# rsp+80: F
	# rsp+88: C
	# rsp+96: D
	# rsp+104: G

	movq %rdi, 16(%rsp)   # ni
	movq %rsi, 24(%rsp)   # nj
	movq %rdx, 32(%rsp)   # nk
	movq %rcx, 40(%rsp)   # nl
	movq %r8, 48(%rsp)    # nm
	movq %r9, 56(%rsp)    # E

	# Stack args (7th-12th): A, B, F, C, D, G
	# Original rsp was at current rsp + 80
	# A at original rsp+0 -> current rsp+80
	# B at original rsp+8 -> current rsp+88
	# F at original rsp+16 -> current rsp+96
	# C at original rsp+24 -> current rsp+104
	# D at original rsp+32 -> current rsp+112
	# G at original rsp+40 -> current rsp+120

	movq 80(%rsp), %rax
	movq %rax, 64(%rsp)   # A
	movq 88(%rsp), %rax
	movq %rax, 72(%rsp)   # B
	movq 96(%rsp), %rax
	movq %rax, 80(%rsp)   # F
	movq 104(%rsp), %rax
	movq %rax, 88(%rsp)   # C
	movq 112(%rsp), %rax
	movq %rax, 96(%rsp)   # D
	movq 120(%rsp), %rax
	movq %rax, 104(%rsp)  # G

	# Part 1: E = A * B
	movq 16(%rsp), %r11       # ni
	movq $0, %r10             # i
.L1_i:
	cmpq %r11, %r10
	jge .L1_done
	movq 24(%rsp), %r12       # nj
	movq $0, %r13             # j
.L1_j:
	cmpq %r12, %r13
	jge .L1_next_i
	# Initialize E[i][j] = 0
	movq %r10, %rax
	movq 24(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 56(%rsp), %rbx       # E
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)

	# k loop
	movq 32(%rsp), %r12       # nk
	movq $0, %r14             # k
.L1_k:
	cmpq %r12, %r14
	jge .L1_j_done
	# Load A[i][k]
	movq 64(%rsp), %rax       # A
	movq %r10, %rcx
	movq 32(%rsp), %r8        # nk
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	# Load B[k][j]
	movq 72(%rsp), %rax       # B
	movq %r14, %rcx
	movq 24(%rsp), %r8        # nj
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	# Multiply
	mulsd %xmm1, %xmm0
	# Add to E[i][j]
	movq %r10, %rax
	movq 24(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 56(%rsp), %rbx       # E
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L1_k
.L1_j_done:
	incl %r13
	jmp .L1_j
.L1_next_i:
	incl %r10
	jmp .L1_i
.L1_done:

	# Part 2: F = C * D
	movq 24(%rsp), %r11       # nj
	movq $0, %r10             # i
.L2_i:
	cmpq %r11, %r10
	jge .L2_done
	movq 40(%rsp), %r12       # nl
	movq $0, %r13             # j
.L2_j:
	cmpq %r12, %r13
	jge .L2_next_i
	# Initialize F[i][j] = 0
	movq %r10, %rax
	movq 40(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 80(%rsp), %rbx       # F
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)

	# k loop
	movq 48(%rsp), %r12       # nm
	movq $0, %r14             # k
.L2_k:
	cmpq %r12, %r14
	jge .L2_j_done
	# Load C[i][k]
	movq 88(%rsp), %rax       # C
	movq %r10, %rcx
	movq 48(%rsp), %r8        # nm
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	# Load D[k][j]
	movq 96(%rsp), %rax       # D
	movq %r14, %rcx
	movq 40(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	# Multiply
	mulsd %xmm1, %xmm0
	# Add to F[i][j]
	movq %r10, %rax
	movq 40(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 80(%rsp), %rbx       # F
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L2_k
.L2_j_done:
	incl %r13
	jmp .L2_j
.L2_next_i:
	incl %r10
	jmp .L2_i
.L2_done:

	# Part 3: G = E * F
	movq 16(%rsp), %r11       # ni
	movq $0, %r10             # i
.L3_i:
	cmpq %r11, %r10
	jge .L3_done
	movq 40(%rsp), %r12       # nl
	movq $0, %r13             # j
.L3_j:
	cmpq %r12, %r13
	jge .L3_next_i
	# Initialize G[i][j] = 0
	movq %r10, %rax
	movq 40(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 104(%rsp), %rbx      # G
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)

	# k loop
	movq 24(%rsp), %r12       # nj
	movq $0, %r14             # k
.L3_k:
	cmpq %r12, %r14
	jge .L3_j_done
	# Load E[i][k]
	movq 56(%rsp), %rax       # E
	movq %r10, %rcx
	movq 24(%rsp), %r8        # nj
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	# Load F[k][j]
	movq 80(%rsp), %rax       # F
	movq %r14, %rcx
	movq 40(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	# Multiply
	mulsd %xmm1, %xmm0
	# Add to G[i][j]
	movq %r10, %rax
	movq 40(%rsp), %rcx
	imulq %rcx, %rax
	addq %r13, %rax
	movq 104(%rsp), %rbx      # G
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L3_k
.L3_j_done:
	incl %r13
	jmp .L3_j
.L3_next_i:
	incl %r10
	jmp .L3_i
.L3_done:

	addq $16, %rsp
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
