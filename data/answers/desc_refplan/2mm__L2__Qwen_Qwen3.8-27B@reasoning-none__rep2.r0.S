	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	subq $16, %rsp

	movsd %xmm0, -8(%rsp)
	movsd %xmm1, -16(%rsp)

	movq 88(%rsp), %r10
	movq 96(%rsp), %r11
	movq 104(%rsp), %r12

	movq %rdi, %r13
	movq %rsi, %r14
	movq %rdx, %r15
	movq %rcx, %rbp

	# Phase 1: zero tmp
	movq $0, %rbx
.Lz_i:
	cmpq %r13, %rbx
	jge .Lz_done
	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rax
	movq $0, %rcx
.Lz_j:
	cmpq %r14, %rcx
	jge .Lz_ni
	movsd $0.0, (%rax, %rcx, 8)
	incl %rcx
	jmp .Lz_j
.Lz_ni:
	incl %rbx
	jmp .Lz_i
.Lz_done:

	# Phase 1: tmp = alpha * A * B
	movq $0, %rbx
.Lp1_i:
	cmpq %r13, %rbx
	jge .Lp1_done

	movq %rbx, %rcx
	imulq %r15, %rcx
	shlq $3, %rcx
	leaq (%r9, %rcx), %rcx     # rcx = &A[i][0]

	movq $0, %rdx
.Lp1_k:
	cmpq %r15, %rdx
	jge .Lp1_ni

	movsd (%rcx, %rdx, 8), %xmm0
	mulsd -8(%rsp), %xmm0

	movq $0, %rsi
.Lp1_j:
	cmpq %r14, %rsi
	jge .Lp1_nk

	# B[k][j]
	movq %rdx, %rax
	imulq %r14, %rax
	addq %rsi, %rax
	shlq $3, %rax
	leaq (%r10, %rax), %rax    # rax = &B[k][j]

	mulsd (%rax), %xmm0

	# tmp[i][j] += xmm0
	# tmp[i][j] at r8 + (rbx*r14 + rsi)*8
	movq %rbx, %rax
	imulq %r14, %rax
	addq %rsi, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rax
	addsd (%rax), %xmm0
	movsd %xmm0, (%rax)

	incl %rsi
	jmp .Lp1_j
.Lp1_nk:
	incl %rdx
	jmp .Lp1_k
.Lp1_ni:
	incl %rbx
	jmp .Lp1_i
.Lp1_done:

	# Phase 2: D = beta * D + tmp * C
	movq $0, %rbx
.Lp2_i:
	cmpq %r13, %rbx
	jge .Lp2_done

	movq %rbx, %rax
	imulq %rbp, %rax
	shlq $3, %rax
	leaq (%r12, %rax), %rax    # rax = &D[i][0]

	movsd -16(%rsp), %xmm0
	movq $0, %rcx
.Lp2_s:
	cmpq %rbp, %rcx
	jge .Lp2_sd
	mulsd (%rax, %rcx, 8), %xmm0
	movsd %xmm0, (%rax, %rcx, 8)
	incl %rcx
	jmp .Lp2_s
.Lp2_sd:

	movq $0, %rcx
.Lp2_j:
	cmpq %r14, %rcx
	jge .Lp2_ni

	# tmp[i][rcx]
	movq %rbx, %rax
	imulq %r14, %rax
	addq %rcx, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rax
	movsd (%rax), %xmm0

	movq $0, %rsi
.Lp2_l:
	cmpq %rbp, %rsi
	jge .Lp2_nj

	# C[rcx][rsi]
	movq %rcx, %rax
	imulq %rbp, %rax
	addq %rsi, %rax
	shlq $3, %rax
	leaq (%r11, %rax), %rax

	mulsd (%rax), %xmm0

	# D[i][rsi]
	movq %rbx, %rax
	imulq %rbp, %rax
	addq %rsi, %rax
	shlq $3, %rax
	leaq (%r12, %rax), %rax
	addsd (%rax), %xmm0
	movsd %xmm0, (%rax)

	incl %rsi
	jmp .Lp2_l
.Lp2_nj:
	incl %rcx
	jmp .Lp2_j
.Lp2_ni:
	incl %rbx
	jmp .Lp2_i
.Lp2_done:

	addq $16, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size mm2, .-mm2
