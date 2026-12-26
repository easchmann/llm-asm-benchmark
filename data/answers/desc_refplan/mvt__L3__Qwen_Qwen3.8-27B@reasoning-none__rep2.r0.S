	.text
	.globl mvt
	.type mvt, @function
mvt:
	movl %edi, %eax
	movl $0, %r10d
	movl %edi, %r11d
	andl $-4, %r11d

.Lrow:
	cmpl %eax, %r10d
	jge .Lend

	movl %r10d, %ebx
	movl %eax, %r12d
	imulq %r12d, %rbx
	shlq $3, %rbx
	addq %r9, %rbx

	movl %r10d, %r12d
	shlq $3, %r12
	addq %r8, %r12
	vmovsd (%r12), %xmm12
	vbroadcastsd %xmm12, %ymm12

	vxorps %ymm0, %ymm0

	movl $0, %r13d
	cmpl %r11d, %r13d
	jge .Lscal

.Lvec:
	movl %r13d, %r12d
	shll $3, %r12d
	lea (%rbx, %r12), %r14
	lea (%rcx, %r12), %r15
	lea (%rdx, %r12), %r16

	vmovups (%r14), %ymm4
	vmovups (%r15), %ymm5
	vmulps %ymm5, %ymm4, %ymm4
	vaddps %ymm4, %ymm0, %ymm0

	vmovups (%r14), %ymm4
	vmulps %ymm12, %ymm4, %ymm4
	vaddps (%r16), %ymm4, %ymm4
	vmovups %ymm4, (%r16)

	addl $4, %r13d
	cmpl %r11d, %r13d
	jl .Lvec

.Lscal:
	# Reduce ymm0
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	vmovhlps %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	movl %r11d, %r13d
	cmpl %eax, %r13d
	jge .Lstore_x1

.Lscal_loop:
	movl %r13d, %r12d
	shll $3, %r12d
	lea (%rbx, %r12), %r14
	lea (%rcx, %r12), %r15
	lea (%rdx, %r12), %r16

	vmovsd (%r14), %xmm4
	vmovsd (%r15), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	addl $1, %r13d
	cmpl %eax, %r13d
	jl .Lscal_loop

.Lstore_x1:
	movl %r10d, %r12d
	shlq $3, %r12
	addq %rsi, %r12
	vmovsd (%r12), %xmm4
	vaddsd %xmm0, %xmm4, %xmm4
	vmovsd %xmm4, (%r12)

	addl $1, %r10d
	jmp .Lrow

.Lend:
	vzeroupper
	ret
	.size mvt, .-mvt
