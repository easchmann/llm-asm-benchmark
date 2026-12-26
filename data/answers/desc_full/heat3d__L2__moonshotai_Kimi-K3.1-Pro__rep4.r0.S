	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125
.LC_quarter:
	.double 0.25

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# r14 = current source, r15 = current destination.
	movq %rdx, %r14
	movq %rcx, %r15

	# Each time step consists of two complete stencil updates.
	leaq (%rdi,%rdi), %rbx

	# r13 = n*n*8 (i stride), rbp = n*8 (j stride).
	movq %rsi, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	movq %rax, %r13
	movq %rsi, %rbp
	shlq $3, %rbp

	# r12 = n-2, the number of interior points along each dimension.
	leaq -2(%rsi), %r12

	# Negative strides used for the i-1 and j-1 neighbors.
	movq %r13, %r10
	negq %r10
	movq %rbp, %r11
	negq %r11

	vbroadcastsd .LC_eighth(%rip), %ymm14
	vbroadcastsd .LC_quarter(%rip), %ymm15

.Lpass:
	# Start at (i,j) = (1,1); offset does not yet include k=1.
	movq %r12, %rdi
	leaq (%r13,%rbp), %rsi

.Li_loop:
	movq %r12, %rdx
	movq %rsi, %rcx

.Lj_loop:
	# Point at source and destination element (i,j,1).
	leaq 8(%r14,%rcx), %r8
	leaq 8(%r15,%rcx), %r9

	# Process four adjacent k values per iteration.
	movq %r12, %rax
	shrq $2, %rax
	testq %rax, %rax
	jz .Lscalar_setup

	.p2align 4
.Lvector_loop:
	vmovupd (%r8), %ymm0             # center

	vmovupd (%r8,%r10), %ymm1        # A(i-1,j,k)
	vmovupd (%r8,%r13), %ymm2        # A(i+1,j,k)
	vaddpd %ymm2, %ymm1, %ymm1

	vmovupd (%r8,%r11), %ymm2        # A(i,j-1,k)
	vmovupd (%r8,%rbp), %ymm3        # A(i,j+1,k)
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm1, %ymm1

	vmovupd -8(%r8), %ymm2           # A(i,j,k-1)
	vmovupd 8(%r8), %ymm3            # A(i,j,k+1)
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm1, %ymm1

	# A + (sum(neighbors)-6*A)/8 = sum(neighbors)/8 + A/4.
	vmulpd %ymm14, %ymm1, %ymm1
	vmulpd %ymm15, %ymm0, %ymm0
	vaddpd %ymm0, %ymm1, %ymm0
	vmovupd %ymm0, (%r9)

	addq $32, %r8
	addq $32, %r9
	decq %rax
	jnz .Lvector_loop

.Lscalar_setup:
	# Only n-2 modulo 4 scalar elements remain in this row.
	movq %r12, %rax
	andq $3, %rax
	jz .Lrow_done

	.p2align 4
.Lscalar_loop:
	vmovsd (%r8), %xmm0

	vmovsd (%r8,%r10), %xmm1
	vmovsd (%r8,%r13), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1

	vmovsd (%r8,%r11), %xmm2
	vmovsd (%r8,%rbp), %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1

	vmovsd -8(%r8), %xmm2
	vmovsd 8(%r8), %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1

	vmulsd %xmm14, %xmm1, %xmm1
	vmulsd %xmm15, %xmm0, %xmm0
	vaddsd %xmm0, %xmm1, %xmm0
	vmovsd %xmm0, (%r9)

	addq $8, %r8
	addq $8, %r9
	decq %rax
	jnz .Lscalar_loop

.Lrow_done:
	addq %rbp, %rcx                 # next j
	decq %rdx
	jnz .Lj_loop

	addq %r13, %rsi                 # next i, resetting j to 1
	decq %rdi
	jnz .Li_loop

	# Alternate A -> B and B -> A without any special-case code.
	xchgq %r14, %r15
	decq %rbx
	jnz .Lpass

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
