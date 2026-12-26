	.globl trmm
	.text
	.type trmm, @function
trmm:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $8, %rsp

	# Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
	vmovsd %xmm0, (%rsp)    # save alpha

	mov %rdi, %r12         # r12 = m
	mov %rsi, %r13         # r13 = n
	mov %rdx, %r14         # r14 = A
	mov %rcx, %r15         # r15 = B

	# Precompute byte strides
	mov %r12, %r8
	shl $3, %r8            # r8 = m*8 (A row stride in bytes)
	mov %r13, %r9
	shl $3, %r9            # r9 = n*8 (B row stride in bytes)

	xor %r10, %r10         # i = 0

.Louter:
	cmp %r12, %r10
	jge .Ldone

	xor %r11, %r11         # j = 0

.Ljloop:
	cmp %r13, %r11
	jge .Lnext_i

	# Check if we can process 4 columns at once
	lea 4(%r11), %rax
	cmp %r13, %rax
	jge .Lscalar

	# === Vector path: process columns j..j+3 ===

	# Load B[i][j..j+3]
	mov %r10, %rax
	imul %r13, %rax        # rax = i * n
	add %r11, %rax         # rax = i*n + j
	lea (%r15,%rax,8), %rax
	vmovupd (%rax), %ymm0

	# k loop
	lea 1(%r10), %rdx
	cmp %r12, %rdx
	jge .Lvec_store

	# &A[(i+1)*m + i]
	mov %rdx, %rax
	imul %r12, %rax
	add %r10, %rax
	lea (%r14,%rax,8), %rbx

	# &B[(i+1)*n + j]
	mov %rdx, %rax
	imul %r13, %rax
	add %r11, %rax
	lea (%r15,%rax,8), %rcx

.Lvec_kloop:
	vmovsd (%rbx), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmovupd (%rcx), %ymm2
	vmulpd %ymm1, %ymm2, %ymm3
	vaddpd %ymm0, %ymm3, %ymm0
	add %r8, %rbx
	add %r9, %rcx
	inc %rdx
	cmp %r12, %rdx
	jl .Lvec_kloop

.Lvec_store:
	vmovsd (%rsp), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm0

	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	lea (%r15,%rax,8), %rax
	vmovupd %ymm0, (%rax)

	add $4, %r11
	jmp .Ljloop

.Lscalar:
	# === Scalar path: process column j ===

	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	lea (%r15,%rax,8), %rax
	vmovsd (%rax), %xmm0

	lea 1(%r10), %rdx
	cmp %r12, %rdx
	jge .Lscl_store

	mov %rdx, %rax
	imul %r12, %rax
	add %r10, %rax
	lea (%r14,%rax,8), %rbx

	mov %rdx, %rax
	imul %r13, %rax
	add %r11, %rax
	lea (%r15,%rax,8), %rcx

.Lscl_kloop:
	vmovsd (%rbx), %xmm1
	vmovsd (%rcx), %xmm2
	vmulsd %xmm1, %xmm2, %xmm3
	vaddsd %xmm0, %xmm3, %xmm0
	add %r8, %rbx
	add %r9, %rcx
	inc %rdx
	cmp %r12, %rdx
	jl .Lscl_kloop

.Lscl_store:
	vmulsd (%rsp), %xmm0, %xmm0

	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	lea (%r15,%rax,8), %rax
	vmovsd %xmm0, (%rax)

	inc %r11
	jmp .Ljloop

.Lnext_i:
	inc %r10
	jmp .Louter

.Ldone:
	add $8, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	vzeroupper
	ret
	.size trmm, .-trmm
