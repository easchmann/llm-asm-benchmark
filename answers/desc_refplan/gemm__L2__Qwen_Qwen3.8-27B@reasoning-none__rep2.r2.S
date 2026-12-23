	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r10
	pushq %r11
	# rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta

	movq %rsi, %rbx
	andq $-4, %rbx
	vbroadcastsd %xmm1, %ymm5

.Lrow:
	# Scale C row by beta
	# Vector part
	movq %rbx, %rax
	testq %rax, %rax
	jz 1f
.Lvb:
	vmovupd 8*(%rcx,%rax), %ymm2
	vmulpd %ymm5, %ymm2, %ymm2
	vmovupd %ymm2, 8*(%rcx,%rax)
	addq $4, %rax
	cmpq %rbx, %rax
	jl .Lvb
1:
	# Scalar part
	movq %rbx, %rax
	cmpq %rsi, %rax
	jge 2f
.Lsb:
	vmovsd 8*(%rcx,%rax), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, 8*(%rcx,%rax)
	addq $1, %rax
	cmpq %rsi, %rax
	jl .Lsb
2:
	# k loop
	movq $0, %r11
	movq %r9, %r10
3:
	cmpq %rdx, %r11
	jge 4f
	# Compute s = alpha * A[i][k]
	movq %r11, %rax
	movsd (%r8,%rax,8), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2
	# Compute pointer to row k of B: B + k*nj*8
	movq %r11, %rax
	imulq %rsi, %rax
	salq $3, %rax
	addq %r9, %rax
	# Vector inner
	movq $0, %r12
	movq %rbx, %r13
	cmpq %r13, %r12
	jge 5f
.Lvi:
	vmovupd 8*(%rax,%r12), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd 8*(%rcx,%r12), %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, 8*(%rcx,%r12)
	addq $4, %r12
	cmpq %r13, %r12
	jl .Lvi
5:
	movq %rbx, %r12
	cmpq %rsi, %r12
	jge 6f
.Lsi:
	vmovsd 8*(%rax,%r12), %xmm3
	vmulsd %xmm2, %xmm3, %xmm3
	vmovsd 8*(%rcx,%r12), %xmm4
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, 8*(%rcx,%r12)
	addq $1, %r12
	cmpq %rsi, %r12
	jl .Lsi
6:
	addq $1, %r11
	jmp 3b
4:
	# Advance
	movq %rsi, %rax
	salq $3, %rax
	addq %rax, %rcx
	movq %rdx, %rax
	salq $3, %rax
	addq %rax, %r8
	decq %rdi
	jnz .Lrow

	vzeroupper
	popq %r11
	popq %r10
	popq %r13
	popq %r12
	popq %rbx
	ret
