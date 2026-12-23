	.text
	.globl jacobi1d
	.type jacobi1d, @function

jacobi1d:
	# Arguments (System V AMD64):
	#   rdi = tsteps
	#   rsi = n
	#   rdx = A
	#   rcx = B

	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rsi, %r12
	sub $2, %r12                        # r12 = n - 2 (number of interior points)

	vmovsd .Lone_third(%rip), %xmm0
	vbroadcastsd %xmm0, %ymm0          # ymm0 = [1/3, 1/3, 1/3, 1/3]

	mov %rdi, %rbx                     # rbx = tsteps (outer loop counter)

.Louter:
	# ================================================================
	# Forward pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2
	# ================================================================
	lea 8(%rdx), %r13                  # r13 = &A[1] (center pointer)
	lea 8(%rcx), %r14                  # r14 = &B[1] (output pointer)

	# Vectorized: groups of 4
	mov %r12, %r11
	shr $2, %r11                        # r11 = (n-2) / 4
	je .Lfwd_scalar

.Lfwd_vec:
	vmovupd -8(%r13), %ymm1            # A[i-1..i+2]
	vmovupd (%r13), %ymm2              # A[i..i+3]
	vmovupd 8(%r13), %ymm3             # A[i+1..i+4]
	vaddpd %ymm2, %ymm1, %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmulpd %ymm0, %ymm4, %ymm4
	vmovupd %ymm4, (%r14)
	add $32, %r13
	add $32, %r14
	dec %r11
	jnz .Lfwd_vec

.Lfwd_scalar:
	# Scalar remainder: (n-2) % 4 elements
	mov %r12, %r11
	and $3, %r11
	je .Lbwd_setup

.Lfwd_scalar_loop:
	movsd -8(%r13), %xmm1
	addsd (%r13), %xmm1
	addsd 8(%r13), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%r14)
	add $8, %r13
	add $8, %r14
	dec %r11
	jnz .Lfwd_scalar_loop

.Lbwd_setup:
	# ================================================================
	# Backward pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2
	# ================================================================
	lea 8(%rcx), %r13                  # r13 = &B[1]
	lea 8(%rdx), %r14                  # r14 = &A[1]

	mov %r12, %r11
	shr $2, %r11
	je .Lbwd_scalar

.Lbwd_vec:
	vmovupd -8(%r13), %ymm1
	vmovupd (%r13), %ymm2
	vmovupd 8(%r13), %ymm3
	vaddpd %ymm2, %ymm1, %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmulpd %ymm0, %ymm4, %ymm4
	vmovupd %ymm4, (%r14)
	add $32, %r13
	add $32, %r14
	dec %r11
	jnz .Lbwd_vec

.Lbwd_scalar:
	mov %r12, %r11
	and $3, %r11
	je .Lbwd_done

.Lbwd_scalar_loop:
	movsd -8(%r13), %xmm1
	addsd (%r13), %xmm1
	addsd 8(%r13), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%r14)
	add $8, %r13
	add $8, %r14
	dec %r11
	jnz .Lbwd_scalar_loop

.Lbwd_done:
	dec %rbx
	jnz .Louter

	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size jacobi1d, .-jacobi1d

	.section .rodata
	.align 8
.Lone_third:
	.quad 0x3FD5555555555555           # 1.0/3.0 in IEEE 754 double
