	.text
	.globl scal
	.type scal, @function

scal:
	# Arguments (System V x86-64):
	# rdi = n
	# rsi = x
	# xmm0 = a

	movq	%rdi, %rcx        # i = 0 (we'll use rcx as counter)
	movq	%rdi, %rax
	andq	$-4, %rax         # rax = n & ~3 (end of vector part)

	# Broadcast a into ymm0 (4 doubles)
	vmovsd	%xmm0, %xmm1     # save a in xmm1 (low qword)
	vbroadcastsd	%xmm1, %ymm0  # broadcast a into ymm0

	# Vector loop: process 4 doubles at a time
	# i from 0 to rax, step 4
	cmpq	%rax, %rcx
	je	.Lscalar_start     # if n < 4, skip vector part

.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi          # x += 32 bytes (4 doubles)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvector_loop

.Lscalar_start:
	cmpq	%rdi, %rcx
	je	.Ldone              # if i == n, we're done

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
