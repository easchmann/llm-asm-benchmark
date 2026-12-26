	.text
	.globl scal
	.type scal, @function

scal:
	# rdi = n, rsi = x, xmm0 = a

	vbroadcastsd ymm0, xmm0       # ymm0 = [a, a, a, a]

	movq   %rsi, %rbx             # rbx = x
	movq   %rdi, %rcx             # rcx = n (original)
	andq   $-4, %r8               # need a copy first
	# Actually: r8 = n & -4
	movq   %rdi, %r8
	andq   $-4, %r8               # r8 = n & -4

	# Vector loop: rdx = element index, 0 to r8-1 step 4
	movq   $0, %rdx

.Lvec_loop:
	movq   %rdx, %rax
	shlq   $3, %rax               # rax = 8*rdx (byte offset)
	vmovupd ymm1, 0(%)
	vmulpd  ymm1, ymm0, ymm1
	vmovupd 0(%), ymm1
	addq   $4, %rdx
	cmpq   %r8, %rdx
	jl     .Lvec_loop

	# Scalar tail: rdx = r8 to rcx-1
	movq   %r8, %rdx

.Lscalar_loop:
	cmpq   %rcx, %rdx
	jae    .Ldone
	movq   %rdx, %rax
	shlq   $3, %rax
	vmovsd  xmm1, 0(%)
	vmulsd  xmm1, xmm0, xmm1
	vmovsd  xmm1, 0(%)
	incl   %rdx
	jmp    .Lscalar_loop

.Ldone:
	vzeroupper
	ret
