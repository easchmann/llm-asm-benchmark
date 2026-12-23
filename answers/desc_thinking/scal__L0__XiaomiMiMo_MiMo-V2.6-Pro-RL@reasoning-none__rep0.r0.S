	.text
	.globl scal
	.type scal, @function
scal:
	# n: %rdi, a: %xmm0, x: %rsi
	testq %rdi, %rdi
	jle .Ldone

	# Broadcast a into %ymm1
	vbroadcastsd %xmm0, %ymm1

	movq %rdi, %rcx          # counter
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
	testq %rcx, %rcx
	jz .Ldone

.Lloop_sse:
	cmpq $2, %rcx
	jl .Lscalar
	movupd (%rsi), %xmm2
	mulpd %xmm0, %xmm2
	movupd %xmm2, (%rsi)
	addq $16, %rsi
	subq $2, %rcx
	jmp .Lloop_sse

.Lscalar:
	movsd (%rsi), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal
