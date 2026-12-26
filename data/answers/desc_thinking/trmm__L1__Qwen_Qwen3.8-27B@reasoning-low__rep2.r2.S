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
	sub $16, %rsp

	# Save alpha (arrives in xmm0)
	vmovsd %xmm0, (%rsp)

	mov %rdi, %r12        # r12 = m
	mov %rsi, %r13        # r13 = n
	mov %rdx, %r14        # r14 = A
	mov %r8, %r15         # r15 = B

	xor %r10, %r10        # i = 0

.Louter:
	cmp %r12, %r10
	jge .Ldone

	xor %r11, %r11        # j = 0

.Ljloop:
	cmp %r13, %r11
	jge .Lnext_i

	# Can we process 4 columns at once?
	lea 4(%r11), %rax
	cmp %r13, %rax
	jge .Lscalar_tail

	# ---- Vector path: columns j..j+3 ----
	# Load B[i][j..j+3]: address = B + i*n + j
	mov %r10, %rax
	imul %r13, %rax       # rax = i * n
	add %r11, %rax        # rax = i*n + j
	add %r15, %rax        # rax = &B[i][j]
	vmovupd (%rax), %ymm0

	# Check if k loop is needed (k from i+1 to m-1)
	lea 1(%r10), %rdx     # rdx = i+1
	cmp %r12, %rdx
	jge .Lstore4

	# Compute A pointer: &A[(i+1)*m + i]
	mov %rdx, %rax
	imul %r12, %rax       # rax = (i+1)*m
	add %r10, %rax        # rax = (i+1)*m + i
	add %r14, %rax        # rax = &A[(i+1)*m + i]
	mov %rax, %rbx        # rbx = A row pointer

	# Compute B pointer: &B[(i+1)*n + j]
	mov %rdx, %rax
	imul %r13, %rax       # rax = (i+1)*n
	add %r11, %rax        # rax = (i+1)*n + j
	add %r15, %rax        # rax = &B[(i+1)*n + j]
	mov %rax, %rcx        # rcx = B row pointer

.Lkloop4:
	vmovsd (%rbx), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmovupd (%rcx), %ymm2
	vmulpd %ymm1, %ymm2, %ymm3
	vaddpd %ymm0, %ymm3, %ymm0
	add %r12, %rbx
	add %r13, %rcx
	inc %rdx
	cmp %r12, %rdx
	jl .Lkloop4

.Lstore4:
	# Multiply by alpha and store back
	vmovsd (%rsp), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm0

	# Store to B[i][j..j+3]
	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	add %r15, %rax
	vmovupd %ymm0, (%rax)

	add $4, %r11
	jmp .Ljloop

.Lscalar_tail:
	# ---- Scalar path: one column at a time ----
	# Load B[i][j]
	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	add %r15, %rax
	vmovsd (%rax), %xmm0

	lea 1(%r10), %rdx
	cmp %r12, %rdx
	jge .Lstores

	# Compute A pointer: &A[(i+1)*m + i]
	mov %rdx, %rax
	imul %r12, %rax
	add %r10, %rax
	add %r14, %rax
	mov %rax, %rbx

	# Compute B pointer: &B[(i+1)*n + j]
	mov %rdx, %rax
	imul %r13, %rax
	add %r11, %rax
	add %r15, %rax
	mov %rax, %rcx

.Lkloops:
	vmovsd (%rbx), %xmm1
	vmovsd (%rcx), %xmm2
	vmulsd %xmm1, %xmm2, %xmm3
	vaddsd %xmm0, %xmm3, %xmm0
	add %r12, %rbx
	add %r13, %rcx
	inc %rdx
	cmp %r12, %rdx
	jl .Lkloops

.Lstores:
	vmovsd (%rsp), %xmm1
	vmulsd %xmm0, %xmm1, %xmm0
	mov %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	add %r15, %rax
	vmovsd %xmm0, (%rax)

	inc %r11
	jmp .Ljloop

.Lnext_i:
	inc %r10
	jmp .Louter

.Ldone:
	add $16, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	vzeroupper
	ret
	.size trmm, .-trmm
