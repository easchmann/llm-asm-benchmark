	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %rbx          # rbx = m
	movq %rsi, %r12          # r12 = n
	movq %rdx, %r13          # r13 = A
	movq %rcx, %r14          # r14 = s
	movq %r8,  %r15          # r15 = q
	movq 8(%rsp), %r10       # r10 = r
	# r9 = p

	vxorpd %ymm0, %ymm0

	# Zero s
	movq %rbx, %r11
	shrq $2, %r11            # r11 = m/4
	xorq %rax, %rax          # rax = 0

	.zvec:
	testq %r11, %r11
	je   .zrem
	vmovupd %ymm0, (%r14, %rax, 8)
	addq $4, %rax
	decq %r11
	jmp  .zvec

	.zrem:
	movq %rbx, %r11
	subq %rax, %r11          # r11 = m - (m/4)*4
	.zremloop:
	testq %r11, %r11
	je   .zdone
	movl $0, (%r14, %rax, 8)
	incq %rax
	decq %r11
	jmp  .zremloop

	.zdone:
	xorq %rdi, %rdi          # i = 0

	.oextest:
	cmpq %r12, %rdi
	jge  .ofinish

	.oloop:
	vbroadcastsd (%r10, %rdi, 8), %ymm1

	movq %rdi, %rax
	imulq %rbx, %rax
	shlq $3, %rax
	addq %r13, %rax          # rax = A[i]

	vxorpd %ymm0, %ymm0

	movq %rax, %rsi
	movq %r9, %rdx
	movq %r14, %rcx
	movq %rbx, %r11          # r11 = m

	# Vector loop
	shrq $2, %r11
	.vloop:
	testq %r11, %r11
	je   .vrem
	vmovupd (%rsi), %ymm2
	vmovupd (%rdx), %ymm3
	vmovupd (%rcx), %ymm4
	vfmadd231pd %ymm3, %ymm2, %ymm0
	vmulpd %ymm1, %ymm2, %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%rcx)
	addq $32, %rsi
	addq $32, %rdx
	addq $32, %rcx
	decq %r11
	jmp  .vloop

	.vrem:
	movq %rbx, %r11
	movq %rbx, %rax
	shrq $2, %rax
	shlq $2, %rax            # rax = (m/4)*4
	subq %rbx, %rax
	notq %rax
	andq $3, %rax
	addq %rax, %r11          # This is getting complicated. Let me use a simpler approach.
	
	# Simpler: after vector loop, remaining = m % 4
	# We can just compute it fresh
	movq %rbx, %r11
	andq $3, %r11
	.sloop:
	testq %r11, %r11
	je   .sdone
	vmovsd (%rsi), %xmm2
	vmovsd (%rdx), %xmm3
	vmovsd (%rcx), %xmm4
	vmulsd %xmm3, %xmm2, %xmm5
	vaddsd %xmm5, %xmm0, %xmm0
	vmulsd %xmm1, %xmm2, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%rcx)
	addq $8, %rsi
	addq $8, %rdx
	addq $8, %rcx
	decq %r11
	jmp  .sloop

	.sdone:
	# Reduce ymm0
	vunpcklpd %ymm0, %ymm0, %ymm2
	vunpckhpd %ymm0, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd %xmm2, (%r15, %rdi, 8)

	incq %rdi
	cmpq %r12, %rdi
	jl   .oloop

	.ofinish:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
