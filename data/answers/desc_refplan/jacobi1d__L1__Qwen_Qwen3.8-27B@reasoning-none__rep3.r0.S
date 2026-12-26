	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.section .rodata
.LC_const_3:
	.quad	3.0
	.size .LC_const_3, 8

	.section .text
	.globl jacobi1d
	.type jacobi1d, @function

jacobi1d:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	# Number of half-steps = 2 * tsteps
	sal	rdi, 1

	# r12 = n - 1  (upper bound for interior index, exclusive: i < n-1 means i <= n-2)
	dec	rsi		# rsi = n - 1

	# Compute vec_chunks = (n-2) / 4
	# n-2 = (n-1) - 1 = rsi - 1
	dec	rax		# rax = n - 2
	mov	r13, rax
	shr	r13, 2		# r13 = (n-2)/4

	# r14 = 4 * r13 + 1  (exclusive upper bound for vector loop i; also scalar start)
	sal	r14, 2
	inc	r14

	# Load 3.0 into ymm2
	vmovsd	ymm2, .LC_const_3(%rip)
	vbroadcastsd	ymm2, ymm2

	# Outer loop: rdi half-steps remaining
.outer_loop:
	test	rdi, rdi
	jle	.Ldone

	# rdx = src, rcx = dst

	# --- Vector part ---
	# i from 1 to r14-1, step 4
	mov	r15, 1			# r15 = i
	mov	rax, rdx			# rax = src
	mov	rbx, rcx			# rbx = dst

.Lvec_loop:
	cmp	r15, r14
	jge	.Lvec_done

	# rax = src, rbx = dst, r15 = i
	# load src[i-1..i+2] at rax + 8*i - 8
	# load src[i..i+3]   at rax + 8*i
	# load src[i+1..i+4] at rax + 8*i + 8

	mov	rax, r15
	sal	rax, 3			# rax = 8*i
	lea	r12, [rdx - 8]		# r12 = src - 8

	vmovupd	ymm0, 8(r12, rax)	# src[i-1..i+2]  (src-8 + 8i = src + 8i - 8)
	vmovupd	ymm1, (rdx, rax)		# src[i..i+3]
	vmovupd	ymm3, 8(rdx, rax)		# src[i+1..i+4]  (src + 8i + 8)

	vaddpd	ymm0, ymm1
	vaddpd	ymm0, ymm3
	vdivpd	ymm0, ymm2

	vmovupd	(rbx, rax), ymm0

	add	r15, 4
	jmp	.Lvec_loop

.Lvec_done:

	# --- Scalar part ---
	# i from r14 to rsi-1 (i.e., i < rsi, where rsi = n-1)
	mov	r15, r14
	mov	rax, rdx			# rax = src
	mov	rbx, rcx			# rbx = dst

.Lscal_loop:
	cmp	r15, rsi
	jge	.Lscal_done

	# i = r15
	# src[i-1] at rax + 8*i - 8
	# src[i]   at rax + 8*i
	# src[i+1] at rax + 8*i + 8

	mov	rax, r15
	sal	rax, 3			# rax = 8*i
	lea	r12, [rdx - 8]		# r12 = src - 8

	vmovsd	xmm0, 8(r12, rax)	# src[i-1]
	vmovsd	xmm1, (rdx, rax)		# src[i]
	vmovsd	xmm2, 8(rdx, rax)		# src[i+1]

	vaddsd	xmm0, xmm1
	vaddsd	xmm0, xmm2
	vdivsd	xmm0, .LC_const_3(%rip)

	vmovsd	(rbx, rax), xmm0

	inc	r15
	jmp	.Lscal_loop

.Lscal_done:

	# Swap src and dst
	xchg	rdx, rcx

	dec	rdi
	jmp	.outer_loop

.Ldone:
	vzeroupper
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size jacobi1d, .-jacobi1d
