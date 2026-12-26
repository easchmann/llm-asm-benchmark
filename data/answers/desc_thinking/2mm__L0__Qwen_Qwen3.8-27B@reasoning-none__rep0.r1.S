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
	movq %rsp, %rbp
	subq $16, %rsp

	movq %rdi, %r10      # ni
	movq %rsi, %r11      # nj
	movq %rdx, %r12      # nk
	movq %rcx, %r13      # nl
	movsd %xmm0, -8(%rbp)   # alpha
	movsd %xmm1, -16(%rbp)  # beta

	movq 64(%rbp), %r14  # tmp
	movq 72(%rbp), %r15  # A
	movq 80(%rbp), %rbx  # B
	movq 88(%rbp), %r8   # C
	movq 96(%rbp), %r9   # D

	# Part 1: tmp = alpha * A * B
	movq $0, %rax
.Lp1_i:
	cmpq %r10, %rax
	jge .Lp1_done
	movq $0, %rcx
.Lp1_j:
	cmpq %r11, %rcx
	jge .Lp1_done_j
	movsd $0.0, %xmm0
	movq %rax, %rdx
	imulq %r12, %rdx
	sall $3, %rdx
	leaq (%r15, %rdx), %rdx    # &A[i*nk]
	leaq (%rbx, %rcx, 8), %r11 # &B[0*nj+j]
	movsd -8(%rbp), %xmm1
	movq $0, %rdi
.Lp1_k:
	cmpq %r12, %rdi
	jge .Lp1_done_k
	movsd (%rdx, %rdi, 8), %xmm2
	movq %rdi, %rax
	imulq %r11, %rax
	movsd (%r11, %rax, 8), %xmm3
	mulsd %xmm2, %xmm3
	mulsd %xmm1, %xmm3
	addsd %xmm3, %xmm0
	incl %rdi
	jmp .Lp1_k
.Lp1_done_k:
	movq %rax, %rdi
	imulq %r11, %rdi
	addq %rcx, %rdi
	sall $3, %rdi
	movsd %xmm0, (%r14, %rdi)
	incl %rcx
	jmp .Lp1_j
.Lp1_done_j:
	incl %rax
	jmp .Lp1_i
.Lp1_done:

	# Part 2: D = beta*D + tmp * C
	movq $0, %rax
.Lp2_i:
	cmpq %r10, %rax
	jge .Lp2_done
	movq $0, %rcx
.Lp2_j:
	cmpq %r13, %rcx
	jge .Lp2_done_j
	movq %rax, %rdi
	imulq %r13, %rdi
	addq %rcx, %rdi
	sall $3, %rdi
	leaq (%r9, %rdi), %rdi
	movsd (%rdi), %xmm0
	movsd -16(%rbp), %xmm1
	mulsd %xmm1, %xmm0
	movq %rax, %rax
	imulq %r11, %rax
	sall $3, %rax
	leaq (%r14, %rax), %r11
	leaq (%r8, %rcx, 8), %r11
	movq $0, %rdi
.Lp2_k:
	cmpq %r11, %rdi
	jge .Lp2_done_k
	movsd (%r11, %rdi, 8), %xmm2
	movq %rdi, %rax
	imulq %r13, %rax
	movsd (%r8, %rax, 8), %xmm3
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm0
	incl %rdi
	jmp .Lp2_k
.Lp2_done_k:
	movsd %xmm0, (%rdi)
	incl %rcx
	jmp .Lp2_j
.Lp2_done_j:
	incl %rax
	jmp .Lp2_i
.Lp2_done:
	leave
	ret
	.size mm2, .-mm2
