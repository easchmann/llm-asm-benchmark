	.text
	.globl scal
	.type scal, @function

scal:
	# rdi = n, rsi = x, xmm0 = a

	# Broadcast a to all four lanes of ymm0
	vbroadcastsd ymm0, xmm0

	# Save x pointer in rax
	movq   %rsi, %rax

	# Compute r8 = n & -4 (end of vector part)
	movq   %rdi, %r8
	andq   $-4, %r8

	# Vector loop: process 4 elements at a time
	# rdx = element index, 0 to r8-1 step 4
	movq   $0, %rdx

.Lvec_loop:
	cmpq   %r8, %rdx
	jge    .Lscalar_part

	# Byte offset = rdx * 8
	leaq   0(,%rdx,8), %rcx
	# rcx = rax + byte_offset
	addq   %rax, %rcx

	vmovupd ymm1, 0(%rcx)
	vmulpd  ymm1, ymm0, ymm1
	vmovupd 0(%rcx), ymm1

	addq   $4, %rdx
	jmp    .Lvec_loop

.Lscalar_part:
	# Scalar tail: rdx = r8 to n-1
	movq   %r8, %rdx
	movq   %rdi, %rcx  # rcx = n

.Lscalar_loop:
	cmpq   %rcx, %rdx
	jge    .Ldone

	# Byte offset = rdx * 8
	leaq   0(,%rdx,8), %r8
	addq   %rax, %r8

	vmovsd  xmm1, 0(%r8)
	vmulsd  xmm1, xmm0, xmm1
	vmovsd  0(%r8), xmm1

	addq   $1, %rdx
	jmp    .Lscalar_loop

.Ldone:
	vzeroupper
	ret
