	.section .text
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
	pushq %r16
	pushq %r17

	movq %rdi, %r17
	movsd %xmm0, 40+72(%rsp)
	movsd %xmm1, 48+72(%rsp)

	movq 8+72(%rsp),  %r10
	movq 16+72(%rsp), %r11
	movq 24+72(%rsp), %rbx
	movq 32+72(%rsp), %r12

	movq %rsi, %r13
	movq %rdx, %r14
	movq %r8,  %r15
	movq %rcx, %rdi
	movq %r9,  %rcx

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq $0, %r8
.L1_outer:
	movq %r8, %rdx
	shlq $3, %rdx
	movsd (%r14, %rdx), %xmm0
	movsd (%r15, %rdx), %xmm1
	vbroadcastsd %xmm0, %ymm2
	vbroadcastsd %xmm1, %ymm3

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx), %rsi

	movq %rdi, %r16
	movq %rcx, %r9

	movq %r17, %rax
	andq $-4, %rax
	movq %rax, %rcx
	shlq $3, %rcx
	lea (%rsi, %rcx), %rax    # rax = end pointer

.L1_vec:
	cmpq %rax, %rsi
	jae .L1_tail

	vmovupd (%r16), %ymm4
	vmovupd (%r9),  %ymm5
	vmovupd (%rsi), %ymm6
	vmulpd %ymm2, %ymm4, %ymm4
	vmulpd %ymm3, %ymm5, %ymm5
	vaddpd %ymm4, %ymm6, %ymm6
	vaddpd %ymm5, %ymm6, %ymm6
	vmovupd %ymm6, (%rsi)

	addq $32, %r16
	addq $32, %r9
	addq $32, %rsi
	jmp .L1_vec

.L1_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9
	movq $0, %rax

.L1_tail_loop:
	testq %r9, %r9
	je .L1_tail_done

	movq %r8, %rdx
	shlq $3, %rdx
	movsd (%r14, %rdx), %xmm0
	movsd (%r15, %rdx), %xmm1

	movsd (%r16), %xmm4
	movsd (%r9),  %xmm5
	vmulsd %xmm0, %xmm4, %xmm4
	vmulsd %xmm1, %xmm5, %xmm5
	vaddsd %xmm4, %xmm5, %xmm4

	movq %r8, %r16
	imulq %r17, %r16
	addq %rax, %r16
	shlq $3, %r16
	addq %r13, %r16
	movsd (%r16), %xmm6
	vaddsd %xmm4, %xmm6, %xmm6
	movsd %xmm6, (%r16)

	addq $8, %r16
	addq $8, %r9
	addq $1, %rax
	jmp .L1_tail_loop

.L1_tail_done:
	addq $1, %r8
	cmpq %r17, %r8
	jb .L1_outer

	# Step 2: x += beta * A^T * y
	movq $0, %r8
.L2_outer:
	movsd (%rbx, %r8, 8), %xmm0
	movsd 48+72(%rsp), %xmm1
	vmulsd %xmm0, %xmm1, %xmm0
	vbroadcastsd %xmm0, %ymm2

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx), %rsi
	movq %r11, %rdx

	movq %r17, %rax
	andq $-4, %rax
	movq %rax, %rcx
	shlq $3, %rcx
	lea (%rsi, %rcx), %rax

.L2_vec:
	cmpq %rax, %rsi
	jae .L2_tail

	vmovupd (%rsi), %ymm3
	vmovupd (%rdx), %ymm4
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rdx)

	addq $32, %rsi
	addq $32, %rdx
	jmp .L2_vec

.L2_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9

.L2_tail_loop:
	testq %r9, %r9
	je .L2_tail_done

	movsd (%rsi), %xmm3
	movsd (%rdx), %xmm4
	vmulsd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm4, %xmm4
	movsd %xmm4, (%rdx)

	addq $8, %rsi
	addq $8, %rdx
	jmp .L2_tail_loop

.L2_tail_done:
	addq $1, %r8
	cmpq %r17, %r8
	jb .L2_outer

	# Step 3: x += z
	movq %r17, %rax
	andq $-4, %rax
	movq %rax, %rcx
	shlq $3, %rcx
	lea (%r11, %rcx), %rax

.L3_vec:
	cmpq %rax, %r11
	jae .L3_tail

	vmovupd (%r11), %ymm2
	vmovupd (%r12), %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r11)

	addq $32, %r11
	addq $32, %r12
	jmp .L3_vec

.L3_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9

.L3_tail_loop:
	testq %r9, %r9
	je .L3_done

	movsd (%r11), %xmm0
	movsd (%r12), %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	movsd %xmm0, (%r11)

	addq $8, %r11
	addq $8, %r12
	jmp .L3_tail_loop

.L3_done:
	# Step 4: w[i] += alpha * dot(A[i], x)
	movq 16+72(%rsp), %r11
	movq $0, %r8

.L4_outer:
	vxorpd %ymm0, %ymm0, %ymm0

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx), %rsi
	movq %r11, %rdx

	movq %r17, %rax
	andq $-4, %rax
	movq %rax, %rcx
	shlq $3, %rcx
	lea (%rsi, %rcx), %rax

.L4_vec:
	cmpq %rax, %rsi
	jae .L4_tail

	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm4, %ymm5, %ymm5
	vaddpd %ymm5, %ymm0, %ymm0

	addq $32, %rsi
	addq $32, %rdx
	jmp .L4_vec

.L4_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9

.L4_tail_loop:
	testq %r9, %r9
	je .L4_tail_done

	movsd (%rsi), %xmm4
	movsd (%rdx), %xmm5
	vmulsd %xmm4, %xmm5, %xmm5
	vaddsd %xmm5, %xmm0, %xmm0

	addq $8, %rsi
	addq $8, %rdx
	jmp .L4_tail_loop

.L4_tail_done:
	vmovdqa %ymm0, 56+72(%rsp)
	movsd 56+72(%rsp), %xmm0
	movsd 64+72(%rsp), %xmm1
	movsd 72+72(%rsp), %xmm2
	movsd 80+72(%rsp), %xmm3
	vaddsd %xmm2, %xmm0, %xmm0
	vaddsd %xmm3, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	movsd 40+72(%rsp), %xmm1
	vmulsd %xmm0, %xmm1, %xmm0
	movsd (%r10, %r8, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	movsd %xmm1, (%r10, %r8, 8)

	addq $1, %r8
	cmpq %r17, %r8
	jb .L4_outer

	vzeroupper
	popl %r17
	popl %r16
	popl %r11
	popl %r10
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
