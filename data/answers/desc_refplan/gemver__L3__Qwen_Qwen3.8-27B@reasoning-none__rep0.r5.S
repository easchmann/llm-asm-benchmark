	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	# rsp now offset by 56; w,x,y,z at 56,64,72,80(%rsp)

	movq 56(%rsp), %r10
	movq 64(%rsp), %r11
	movq 72(%rsp), %rbx
	movq 80(%rsp), %r12

	movq %rdi, %r14
	andq $~3, %r15

	vmovsd %xmm0, -8(%rsp)
	vmovsd %xmm1, -16(%rsp)

	# Step 1
	movq %r14, %r13
1:
	testq %r13, %r13
	jle 3f
	decq %r13
	vmovsd (%rdx,%r13,8), %xmm0
	vbroadcastsd %xmm0, %ymm0
	vmovsd (%r8,%r13,8), %xmm1
	vbroadcastsd %xmm1, %ymm1

	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax
	movq %r15, %rcx
	movq %rax, %rdi
	movq %rcx, %rsi
	movq %rcx, %rdx

	movq 88(%rsp), %rsi
	movq 96(%rsp), %rdx

2:
	testq %rcx, %rcx
	jle 4f
	vmovupd (%rdi), %ymm2
	vmovupd 16(%rdi), %ymm3
	vmovupd (%rsi), %ymm4
	vmovupd 16(%rsi), %ymm5
	vmovupd (%rdx), %ymm6
	vmovupd 16(%rdx), %ymm7
	vmulpd %ymm4, %ymm0, %ymm4
	vaddpd %ymm4, %ymm2, %ymm2
	vmulpd %ymm6, %ymm1, %ymm6
	vaddpd %ymm6, %ymm2, %ymm2
	vmulpd %ymm5, %ymm0, %ymm5
	vaddpd %ymm5, %ymm3, %ymm3
	vmulpd %ymm7, %ymm1, %ymm7
	vaddpd %ymm7, %ymm3, %ymm3
	vmovupd %ymm2, (%rdi)
	vmovupd %ymm3, 16(%rdi)
	addq $32, %rdi
	addq $32, %rsi
	addq $32, %rdx
	decq %rcx
	jmp 2b
4:
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 5f
	movq %r15, %rcx
6:
	vmovsd (%rsi,%rcx,8), %xmm4
	vmovsd (%rdx,%rcx,8), %xmm6
	vmovsd (%rdi,%rcx,8), %xmm2
	vmulpd %xmm4, %xmm0, %xmm4
	vaddpd %xmm4, %xmm2, %xmm2
	vmulpd %xmm6, %xmm1, %xmm6
	vaddpd %xmm6, %xmm2, %xmm2
	vmovsd %xmm2, (%rdi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 6b
5:
	jmp 1b
3:
	# Step 2
	movq %r14, %r13
7:
	testq %r13, %r13
	jle 9f
	decq %r13
	vmovsd (%rbx,%r13,8), %xmm0
	vmulsd -16(%rsp), %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0

	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax

	movq %r15, %rcx
	movq %rax, %rdi
	movq %r11, %rsi

8:
	testq %rcx, %rcx
	jle 10f
	vmovupd (%rdi), %ymm1
	vmovupd 16(%rdi), %ymm2
	vmovupd (%rsi), %ymm3
	vmovupd 16(%rsi), %ymm4
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, %ymm3, %ymm3
	vmulpd %ymm0, %ymm2, %ymm2
	vaddpd %ymm2, %ymm4, %ymm4
	vmovupd %ymm3, (%rsi)
	vmovupd %ymm4, 16(%rsi)
	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 8b
10:
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 11f
	movq %r15, %rcx
12:
	vmovsd (%rdi,%rcx,8), %xmm1
	vmovsd (%rsi,%rcx,8), %xmm3
	vmulpd %xmm0, %xmm1, %xmm1
	vaddpd %xmm1, %xmm3, %xmm3
	vmovsd %xmm3, (%rsi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 12b
11:
	jmp 7b
9:
	# Step 3
	movq %r15, %rcx
	movq %r11, %rdi
	movq %r12, %rsi
13:
	testq %rcx, %rcx
	jle 15f
	vmovupd (%rdi), %ymm0
	vmovupd 16(%rdi), %ymm1
	vmovupd (%rsi), %ymm2
	vmovupd 16(%rsi), %ymm3
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm1, %ymm1
	vmovupd %ymm0, (%rdi)
	vmovupd %ymm1, 16(%rdi)
	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 13b
15:
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 16f
	movq %r15, %rcx
17:
	vmovsd (%rdi,%rcx,8), %xmm0
	vmovsd (%rsi,%rcx,8), %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, (%rdi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 17b
16:
	# Step 4
	movq %r14, %r13
18:
	testq %r13, %r13
	jle 20f
	decq %r13
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax
	vpxor %ymm0, %ymm0, %ymm0
	movq %r15, %rcx
	movq %rax, %rdi
	movq %r11, %rsi
19:
	testq %rcx, %rcx
	jle 21f
	vmovupd (%rdi), %ymm1
	vmovupd 16(%rdi), %ymm2
	vmovupd (%rsi), %ymm3
	vmovupd 16(%rsi), %ymm4
	vmulpd %ymm1, %ymm3, %ymm1
	vmulpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 19b
21:
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 22f
	movq %r15, %rcx
23:
	vmovsd (%rdi,%rcx,8), %xmm1
	vmovsd (%rsi,%rcx,8), %xmm2
	vmulpd %xmm1, %xmm2, %xmm1
	vaddpd %xmm1, %ymm0, %ymm0
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 23b
22:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vextractf128 $1, %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	vmulsd -8(%rsp), %xmm0, %xmm0
	vmovsd (%r10,%r13,8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r10,%r13,8)
	jmp 18b
20:
	vzeroupper
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
