	.globl trmm
	.type trmm, @function
	.text

trmm:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12		# r12 = m
	mov %rsi, %r13		# r13 = n
	mov %rdx, %r14		# r14 = A
	mov %rcx, %r15		# r15 = B
	# xmm0 = alpha

	xor %rbx, %rbx		# i = 0

.Louter:
	cmp %rbx, %r12
	jge .Ldone

	# B_row_i = B + i*n
	mov %r13, %rax
	imul %rbx, %rax, %rax
	lea (%r15, %rax, 8), %rax	# rax = &B[i*n]

	# k = i+1
	lea (%rbx, $1), %rcx
	cmp %rcx, %r12
	jge .Lscale

.Linner:
	# a_val = A[k*m + i]
	mov %r12, %r11
	imul %rcx, %r11, %r11
	add %rbx, %r11
	movsd (%r14, %r11, 8), %xmm1

	# B_row_k = B + k*n
	mov %r13, %r11
	imul %rcx, %r11, %r11
	lea (%r15, %r11, 8), %r11	# r11 = &B[k*n]

	# Vectorized: B[i*n+j] += a_val * B[k*n+j] for j=0..n-1
	vmovddup %xmm1, %ymm2		# broadcast a_val to 4 lanes

	xor %rdx, %rdx		# offset = 0
	mov %r13, %r10		# remaining = n

	cmp $4, %r10
	jb .Ltail1

.Lvec1:
	vmulpd %ymm2, (%r11, %rdx, 8), %ymm3
	vaddpd (%rax, %rdx, 8), %ymm3
	vmovupd %ymm3, (%rax, %rdx, 8)
	add $4, %rdx
	sub $4, %r10
	cmp $4, %r10
	jge .Lvec1

.Ltail1:
	test %r10, %r10
	jz .Lnext_k
	movsd (%r11, %rdx, 8), %xmm3
	mulsd %xmm1, %xmm3
	addsd (%rax, %rdx, 8), %xmm3
	movsd %xmm3, (%rax, %rdx, 8)
	inc %rdx
	dec %r10
	jmp .Ltail1

.Lnext_k:
	inc %rcx
	cmp %rcx, %r12
	jl .Linner

.Lscale:
	# Scale row i by alpha: B[i*n+j] *= alpha
	vmovddup %xmm0, %ymm2		# broadcast alpha
	xor %rdx, %rdx
	mov %r13, %r10

	cmp $4, %r10
	jb .Lscale_tail

.Lscale_vec:
	vmulpd %ymm2, (%rax, %rdx, 8), %ymm3
	vmovupd %ymm3, (%rax, %rdx, 8)
	add $4, %rdx
	sub $4, %r10
	cmp $4, %r10
	jge .Lscale_vec

.Lscale_tail:
	test %r10, %r10
	jz .Lnext_i
	mulsd %xmm0, (%rax, %rdx, 8)
	inc %rdx
	dec %r10
	jmp .Lscale_tail

.Lnext_i:
	inc %rbx
	jmp .Louter

.Ldone:
	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size trmm, .-trmm
