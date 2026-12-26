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
	movq %rbx, %r12
	testq %r12, %r12
	jz 1f
	movq $0, %r13
.Lvb:
	vmovupd 8*(%rcx,%r13), %ymm2
	vmulpd %ymm5, %ymm2, %ymm2
	vmovupd %ymm2, 8*(%rcx,%r13)
	addq $4, %r13
	cmpq %r12, %r13
	jl .Lvb
1:
	# Scalar part
	movq %rbx, %r13
	cmpq %rsi, %r13
	jge 2f
.Lsb:
	vmovsd 8*(%rcx,%r13), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, 8*(%rcx,%r13)
	addq $1, %r13
	cmpq %rsi, %r13
	jl .Lsb
2:
	# k loop
	movq $0, %r11
	movq %r9, %r10
3:
	cmpq %rdx, %r11
	jge 4f
	# Compute s = alpha * A[i][k]
	movq %r11, %r13
	movsd (%r8,%r13,8), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2
	# Vector inner
	movq %rbx, %r12
	testq %r12, %r12
	jz 5f
	movq $0, %r13
.Lvi:
	vmovupd 8*(%r10,%r13), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd 8*(%rcx,%r13), %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, 8*(%rcx,%r13)
	addq $4, %r13
	cmpq %r12, %r13
	jl .Lvi
5:
	# Scalar inner
	movq %rbx, %r13
	cmpq %rsi, %r13
	jge 6f
.Lsi:
	vmovsd 8*(%r10,%r13), %xmm3
	vmulsd %xmm2, %xmm3, %xmm3
	vmovsd 8*(%rcx,%r13), %xmm4
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, 8*(%rcx,%r13)
	addq $1, %r13
	cmpq %rsi, %r13
	jl .Lsi
6:
	movq %rsi, %r12
	salq $3, %r12
	addq %r12, %r10
	addq $1, %r11
	jmp 3b
4:
	# Advance
	movq %rsi, %r12
	salq $3, %r12
	addq %r12, %rcx
	movq %rdx, %r12
	salq $3, %r12
	addq %r12, %r8
	decq %rdi
	jnz .Lrow

	vzeroupper
	popq %r11
	popq %r10
	popq %r13
	popq %r12
	popq %rbx
	ret
