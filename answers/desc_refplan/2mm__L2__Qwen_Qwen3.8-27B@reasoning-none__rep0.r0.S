	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq 56(%rsp), %r10
	movq 64(%rsp), %r11
	movq 72(%rsp), %r12

	vmovsd %xmm0, %xmm2
	vbroadcastsd %xmm1, %ymm3

	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9, B=r10, C=r11, D=r12

	movq $0, %rbx
.Lp1i:
	cmpq %rdi, %rbx
	jge .Lp1done

	movq %rbx, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r8, %rax
	movq %rax, %r13

	movq %rbx, %rax
	imulq %rdx, %rax
	shlq $3, %rax
	addq %r9, %rax
	movq %rax, %r14

	movq %rsi, %r15
	andq $-4, %r15
	movq %r13, %rax
	vxorps %ymm4, %ymm4
	movq %r15, %rcx
	shrq $2, %rcx
.Lz1v:
	testq %rcx, %rcx
	jle .Lz1vd
	vmovups %ymm4, 0(%rax)
	addq $32, %rax
	decq %rcx
	jmp .Lz1v
.Lz1vd:
	movq %rsi, %rcx
	subq %r15, %rcx
.Lz1s:
	testq %rcx, %rcx
	jle .Lz1sd
	movsd %xmm4, 0(%rax)
	addq $8, %rax
	decq %rcx
	jmp .Lz1s
.Lz1sd:

	movq $0, %rbp
.Lp1k:
	cmpq %rdx, %rbp
	jge .Lp1kd

	movq %rbp, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd 0(%rax), %xmm5
	vmulsd %xmm2, %xmm5, %xmm5
	vbroadcastsd %xmm5, %ymm5

	movq %rbp, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r10, %rax
	movq %rax, %r15

	movq %r13, %rax
	movq %rsi, %rcx
	andq $-4, %rcx
	shrq $2, %rcx
.Lp1iv:
	testq %rcx, %rcx
	jle .Lp1ivd
	vmovups 0(%r15), %ymm6
	vmulps %ymm5, %ymm6, %ymm6
	vaddps 0(%rax), %ymm6, %ymm7
	vmovups %ymm7, 0(%rax)
	addq $32, %rax
	addq $32, %r15
	decq %rcx
	jmp .Lp1iv
.Lp1ivd:
	movq %rsi, %rcx
	andq $-4, %rcx
	movq %rsi, %rax
	subq %rcx, %rax
.Lp1is:
	testq %rax, %rax
	jle .Lp1isd
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%r13), %xmm6, %xmm7
	# Wait, r13 is &tmp[i][0] but we need to advance it. We lost the position.
	# rax was the scalar tail count, but we also need the pointer.
	# The vector loop ended with rax pointing past the vector part of tmp row.
	# But we clobbered rax for the count. Let me fix.
