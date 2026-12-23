	.text
	.globl atax
	.type atax, @function
	.p2align 4

atax:
	pushq %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx
	subq $8, %rsp

	movq %rdi, %r12
	movq %rsi, %rbx
	movq %rdx, %r13
	movq %rcx, %r14
	movq %r8,  %r15
	movq %r9,  %rbp

	vxorps %ymm0, %ymm0, %ymm0

	# Zero y[0..n-1]
	movq %rbx, %r10
	testq %r10, %r10
	jz .L_main

.L_zero_y:
	movq %rbx, %r11
	shrq $2, %r11
	testq %r11, %r11
	jz .L_zero_y_tail

.L_zero_y_vec:
	vmovaps %ymm0, (%r15)
	addq $32, %r15
	decq %r11
	jnz .L_zero_y_vec

.L_zero_y_tail:
	movq %rbx, %r11
	andq $3, %r11
	testq %r11, %r11
	jz .L_main

.L_zero_y_scalar:
	vmovsd %xmm0, (%r15)
	addq $8, %r15
	decq %r11
	jnz .L_zero_y_scalar

.L_main:
	movq $0, %r10

.L_outer:
	cmpq %r12, %r10
	je .L_finish

	movq %r10, %r8
	imulq %rbx, %r8
	leaq 0(%r13,%r8,8), %r8

	vxorps %ymm1, %ymm1, %ymm1

	movq %rbx, %r11
	shrq $2, %r11
	testq %r11, %r11
	jz .L_dot_vec_done

.L_dot_vec:
	vmovupd (%r8), %ymm2
	addq $32, %r8
	vmovupd (%r14), %ymm3
	addq $32, %r14
	vfmadd231pd %ymm3, %ymm2, %ymm1
	decq %r11
	jnz .L_dot_vec

.L_dot_vec_done:
	movq %rbx, %r11
	andq $3, %r11
	testq %r11, %r11
	jz .L_dot_reduce

.L_dot_scalar:
	vmovsd (%r8), %xmm4
	addq $8, %r8
	vmovsd (%r14), %xmm5
	addq $8, %r14
	vmulsd %xmm5, %xmm4, %xmm5
	vaddsd %xmm5, %xmm1, %xmm1
	decq %r11
	jnz .L_dot_scalar

.L_dot_reduce:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd %xmm2, %xmm1, %xmm1
	vpermilpd $1, %xmm1, %xmm2
	vaddpd %xmm1, %xmm2, %xmm1

	vmovsd %xmm1, 0(%rbp,%r10,8)

	vbroadcastsd %xmm1, %ymm1

	movq %r10, %r8
	imulq %rbx, %r8
	leaq 0(%r13,%r8,8), %r8

	movq %rbx, %r11
	shrq $2, %r11
	testq %r11, %r11
	jz .L_y_vec_done

.L_y_vec:
	vmovupd (%r8), %ymm2
	addq $32, %r8
	vmovupd (%r15), %ymm3
	addq $32, %r15
	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm2, %ymm3, %ymm3
	vmovupd (%r15), %ymm3
	subq $32, %r15
	decq %r11
	jnz .L_y_vec

.L_y_vec_done:
	movq %rbx, %r11
	andq $3, %r11
	testq %r11, %r11
	jz .L_next

.L_y_scalar:
	vmovsd (%r8), %xmm4
	addq $8, %r8
	vmulsd %xmm1, %xmm4, %xmm4
	vmovsd (%r15), %xmm5
	addq $8, %r15
	vaddsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, -8(%r15)
	decq %r11
	jnz .L_y_scalar

.L_next:
	incq %r10
	jmp .L_outer

.L_finish:
	addq $8, %rsp
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	popq %rbp
	ret

	.size atax, .-atax
