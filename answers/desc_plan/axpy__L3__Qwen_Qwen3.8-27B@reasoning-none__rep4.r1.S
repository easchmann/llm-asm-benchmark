	.text
	.globl axpy
	.type axpy, @function

axpy:
	# Arguments:
	# %rdi = n
	# %rsi = a (double in low 64 bits)
	# %rdx = x
	# %rcx = y

	# Save a in xmm3 for scalar use
	movsd %rsi, %xmm3

	# Broadcast a to ymm0
	vbroadcastsd %xmm3, %ymm0

	# Compute n/4 and n%4
	movq %rdi, %rax
	shrq $2, %rax          # rax = n / 4
	movq %rdi, %rsi
	andl $3, %esi          # esi = n % 4

	# Vectorized main loop
	test %rax, %rax
	jz .Lscalar_loop

.Lvec_loop:
	vmovupd %ymm1, (%rdx)
	vmovupd %ymm2, (%rcx)
	vmulpd %ymm1, %ymm0, %ymm1
	vaddpd %ymm2, %ymm1, %ymm2
	vmovupd %ymm2, (%rcx)
	addq $32, %rdx
	addq $32, %rcx
	decq %rax
	jnz .Lvec_loop

.Lscalar_loop:
	test %esi, %esi
	jz .Ldone

.Lscalar_iter:
	movsd %xmm1, (%rdx)
	mulsd %xmm3, %xmm1
	addsd %xmm1, (%rcx)
	addq $8, %rdx
	addq $8, %rcx
	decq %rsi
	jnz .Lscalar_iter

.Ldone:
	ret
	.size axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
