	.text
	.globl scal
	.type scal, @function
scal:
	# n: %rdi, a: %xmm0, x: %rsi
	testq %rdi, %rdi
	jle .Ldone

	# Broadcast a into all lanes
	vbroadcastsd %xmm0, %ymm1     # ymm1 = (a,a,a,a)
	vmovddup   %xmm0, %xmm6       # xmm6 = (a,a)

	movq %rdi, %rcx
.Lloop_avx:
	cmpq $4, %rcx
	jl .Ltail
	vmovupd (%rsi), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)
	addq $32, %rsi
	subq $4, %rcx
	jmp .Lloop_avx

.Ltail:
	# rcx = remaining count (0..3)
	cmpq $2, %rcx
	jl .Lscalar
	movupd (%rsi), %xmm2
	mulpd %xmm6, %xmm2
	movupd %xmm2, (%rsi)
	addq $16, %rsi
	subq $2, %rcx

.Lscalar:
	testq %rcx, %rcx
	jz .Ldone
	movsd (%rsi), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal
