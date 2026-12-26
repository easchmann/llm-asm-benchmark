	.text
	.globl mm3
	.type mm3, @function

.macro MATMUL rows, cols, inner, Pdisp, Qdisp, Xdisp
	movq \Pdisp(%rbp), %rdi	# P
	movq \Qdisp(%rbp), %rsi	# Q
	movq \Xdisp(%rbp), %rdx	# X

	xorl %r8d, %r8d			# i = 0
1:	# outer loop
	cmpq \rows, %r8
	jge 9f

	# r9 = P + i*inner
	movq %r8, %rax
	imulq \inner, %rax
	leaq (%rdi, %rax,8), %r9

	xorl %ecx, %ecx			# j = 0
2:	# vector block: process 8 columns
	# if j+8 > cols, go to tail
	leaq 8(%rcx), %rax
	cmpq \cols, %rax
	jg 8f

	# r10 = X + (i*cols+j)*8
	movq %r8, %rax
	imulq \cols, %rax
	addq %rcx, %rax
	leaq (%rdx, %rax,8), %r10

	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1

	xorl %r11d, %r11d		# k = 0
3:
	cmpq \inner, %r11
	jge 7f

	# broadcast P[i*inner+k]
	vbroadcastsd (%r9, %r11,8), %ymm2

	# Q offset = k*cols + j
	movq %r11, %rax
	imulq \cols, %rax
	addq %rcx, %rax

	vmovupd (%rsi, %rax,8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm5
	vaddpd %ymm5, %ymm0, %ymm0

	vmovupd 32(%rsi, %rax,8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm5
	vaddpd %ymm5, %ymm1, %ymm1

	incq %r11
	jmp 3b

7:	# vector store
	vmovupd %ymm0, (%r10)
	vmovupd %ymm1, 32(%r10)

	addq $8, %rcx
	jmp 2b

8:	# tail start
	cmpq \cols, %rcx
	jge 4f
5:	# scalar tail for one column
	movq %r8, %rax
	imulq \cols, %rax
	addq %rcx, %rax
	leaq (%rdx, %rax,8), %r10

	vxorpd %xmm0, %xmm0, %xmm0
	xorl %r11d, %r11d
6:	# scalar k loop
	cmpq \inner, %r11
	jge 7f
	vmovsd (%r9, %r11,8), %xmm1
	movq %r11, %rax
	imulq \cols, %rax
	addq %rcx, %rax
	vmovsd (%rsi, %rax,8), %xmm2
	vmulsd %xmm1, %xmm2, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	incq %r11
	jmp 6b
7:	# tail store
	vmovsd %xmm0, (%r10)
	incq %rcx
	cmpq \cols, %rcx
	jl 5b
	jmp 4f

4:	# increment i
	incq %r8
	jmp 1b
9:
.endm

mm3:
	# prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $128, %rsp

	# save sizes
	movq %rdi, %r12		# ni
	movq %rsi, %r13		# nj
	movq %rdx, %r14		# nk
	movq %rcx, %r15		# nl
	movq %r8,  %rbx		# nm

	# save pointers to stack locals
	movq %r9, -104(%rbp)	# E
	movq 16(%rbp), %rax
	movq %rax, -96(%rbp)	# A
	movq 24(%rbp), %rax
	movq %rax, -88(%rbp)	# B
	movq 32(%rbp), %rax
	movq %rax, -80(%rbp)	# F
	movq 40(%rbp), %rax
	movq %rax, -72(%rbp)	# C
	movq 48(%rbp), %rax
	movq %rax, -64(%rbp)	# D
	movq 56(%rbp), %rax
	movq %rax, -56(%rbp)	# G

	# E = A * B
	MATMUL %r12, %r13, %r14, -96, -88, -104

	# F = C * D
	MATMUL %r13, %r15, %rbx, -72, -64, -80

	# G = E * F
	MATMUL %r12, %r15, %r13, -104, -80, -56

	# epilogue
	addq $128, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

.size mm3, .-mm3
