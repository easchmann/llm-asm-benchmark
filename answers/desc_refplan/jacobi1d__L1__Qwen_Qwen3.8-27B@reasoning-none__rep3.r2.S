	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.section .rodata
.LC_const_3:
	.quad	3.0
	.size .LC_const_3, 8

	.section .text

jacobi1d:
	# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

	# All caller-saved registers used; no need to save anything
	# Use: rdi (half-steps), rsi (n-1), rdx (src), rcx (dst),
	#      r13 (vec_end = 1 + ((n-2)/4)*4), r14 (n-1 = exclusive scalar end),
	#      r15 (loop index i), rax (address base),
	#      ymm0, ymm1, ymm3 temps, ymm2 = 3.0

	# r14 = n - 1 (exclusive upper bound for interior index i)
	mov	r14, rsi
	dec	r14

	# r13 = 1 + ((n-2) / 4) * 4  (exclusive upper bound for vector loop, also scalar start)
	mov	r13, rsi
	dec	r13			# r13 = n - 2
	shr	r13, 2		# (n-2)/4
	sal	r13, 2		# ((n-2)/4)*4
	add	r13, 1		# +1

	# Load 3.0 into ymm2
	vmovsd	ymm2, .LC_const_3(%rip)
	vbroadcastsd	ymm2, ymm2

	# Outer loop: 2 * tsteps half-steps
	sal	rdi, 1

.Lhalf_loop:
	test	rdi, rdi
	jle	.Ldone

	# rdx = src, rcx = dst

	# --- Vector part: i from 1 to r13-1, step 4 ---
	mov	r15d, 1
.Lvec_loop:
	cmp	r15, r13
	jge	.Lvec_done

	# r15 = i
	# addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
	# dst + 8*i
	lea	rax, 8(%rdx, r15, 8)		# rax = src + 8*i
	# src[i-1..i+2] at rax - 8
	vmovupd	ymm0, -8(%rax)
	# src[i..i+3]   at rax
	vmovupd	ymm1, (%rax)
	# src[i+1..i+4] at rax + 8
	vmovupd	ymm3, 8(%rax)

	vaddpd	ymm0, ymm1
	vaddpd	ymm0, ymm3
	vdivpd	ymm0, ymm2

	vmovupd	(%rcx, r15, 8), ymm0

	add	r15, 4
	jmp	.Lvec_loop

.Lvec_done:
	# --- Scalar part: i from r13 to r14-1 ---
	mov	r15, r13
.Lscal_loop:
	cmp	r15, r14
	jge	.Lscal_done

	# i = r15
	lea	rax, 8(%rdx, r15, 8)		# rax = src + 8*i
	vmovsd	xmm0, -8(%rax)		# src[i-1]
	vmovsd	xmm1, (%rax)		# src[i]
	vmovsd	xmm2, 8(%rax)		# src[i+1]

	vaddsd	xmm0, xmm1
	vaddsd	xmm0, xmm2
	vdivsd	xmm0, .LC_const_3(%rip)

	vmovsd	(%rcx, r15, 8), xmm0

	inc	r15
	jmp	.Lscal_loop

.Lscal_done:
	# Swap src and dst
	xchg	rdx, rcx

	dec	rdi
	jmp	.Lhalf_loop

.Ldone:
	vzeroupper
	ret

	.size jacobi1d, .-jacobi1d
