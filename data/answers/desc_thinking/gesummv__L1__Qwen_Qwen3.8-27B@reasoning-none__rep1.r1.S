	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	subq $32, %rsp

	movapd %xmm0, 0(%rsp)
	movapd %xmm1, 8(%rsp)

	movq %r9, %r10
	movq %rdi, %r15

	cmpq $0, %r15
	je .Lend

	movq $0, %r12
.Lrow_loop:
	cmpq %r15, %r12
	je .Ldone_rows

	movq %r12, %rbx
	imulq %r15, %rbx
	leaq 0(%rsi, %rbx, 8), %rbx

	movq %r12, %r13
	imulq %r15, %r13
	leaq 0(%rdx, %r13, 8), %r13

	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %xmm4, %xmm4, %xmm4   # scalar tail accA
	vxorpd %xmm5, %xmm5, %xmm5   # scalar tail accB

	movq %r15, %r14
	shr $2, %r14
	movq $0, %r11

.Lvec_loop:
	cmpq %r14, %r11
	je .Lvec_done

	movq %r11, %r10
	salq $5, %r10

	vmovupd 0(%r8, %r10, 1), %ymm2
	vmovupd 0(%rbx, %r10, 1), %ymm3
	vmovupd 0(%r13, %r10, 1), %ymm4

	vmulpd %ymm2, %ymm3, %ymm6
	vaddpd %ymm6, %ymm0, %ymm0

	vmulpd %ymm2, %ymm4, %ymm6
	vaddpd %ymm6, %ymm1, %ymm1

	addq $1, %r11
	jmp .Lvec_loop

.Lvec_done:
	movq %r15, %r14
	shr $2, %r14
	salq $2, %r14
	movq %r15, %r11

.Ltail_loop:
	cmpq %r11, %r14
	je .Ltail_done

	movq %r14, %r10
	salq $3, %r10

	movlpd 0(%r8, %r10, 1), %xmm2
	movlpd 0(%rbx, %r10, 1), %xmm3
	mulpd %xmm2, %xmm3
	addpd %xmm3, %xmm4

	movlpd 0(%r13, %r10, 1), %xmm3
	mulpd %xmm2, %xmm3
	addpd %xmm3, %xmm5

	addq $1, %r14
	jmp .Ltail_loop

.Ltail_done:
	# Add scalar tail accumulators to ymm0[0] and ymm1[0]
	# ymm0[0] is in the low 64 bits of ymm0
	vextractf128 $0, %ymm0, %xmm3
	addpd %xmm4, %xmm3
	vinsertf128 %xmm3, %ymm0, %ymm0

	vextractf128 $0, %ymm1, %xmm3
	addpd %xmm5, %xmm3
	vinsertf128 %xmm3, %ymm1, %ymm1

	# Reduce accA (ymm0)
	vmovapd %ymm0, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm2
	vaddpd %xmm3, %xmm2, %xmm2
	movapd %xmm2, %xmm3
	shufpd $1, %xmm3, %xmm3
	addpd %xmm3, %xmm2
	movlpd %xmm2, (%rcx, %r12, 8)

	# Reduce accB (ymm1)
	vmovapd %ymm1, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm2
	vaddpd %xmm3, %xmm2, %xmm2
	movapd %xmm2, %xmm3
	shufpd $1, %xmm3, %xmm3
	addpd %xmm3, %xmm2

	# y[i] = alpha * tmp[i] + beta * accB_sum
	movapd 0(%rsp), %xmm0
	movapd 8(%rsp), %xmm1
	movlpd (%rcx, %r12, 8), %xmm3
	vmulpd %xmm0, %xmm3, %xmm3
	vmulpd %xmm1, %xmm2, %xmm2
	vaddpd %xmm3, %xmm2, %xmm2
	movlpd %xmm2, (%r10, %r12, 8)

	addq $1, %r12
	jmp .Lrow_loop

.Ldone_rows:
	addq $32, %rsp
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

.Lend:
	addq $32, %rsp
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gesummv, .-gesummv
