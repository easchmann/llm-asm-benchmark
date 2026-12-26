	.text
	.globl bicg
	.type bicg, @function
bicg:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# After 5 pushes the return address is at 40(%rsp),
	# so the 7th argument (r) is at 48(%rsp).
	movq 48(%rsp), %r10        # r

	vpxor %ymm15, %ymm15, %ymm15

	# ---- Zero s (m doubles) ----
	movq %rcx, %r11
	movq %rdi, %rbx
.Lzero_s:
	vmovsd %xmm15, (%r11)
	addq $8, %r11
	decq %rbx
	jnz .Lzero_s

	# ---- Zero q (n doubles) ----
	movq %r8, %r11
	movq %rsi, %rbx
.Lzero_q:
	vmovsd %xmm15, (%r11)
	addq $8, %r11
	decq %rbx
	jnz .Lzero_q

	# ---- Main loop over rows i = 0 .. n-1 ----
	xorq %r12, %r12            # i
.Lrow_loop:
	vbroadcastsd (%r10,%r12,8), %ymm1   # r[i] broadcast to 4 lanes

	xorq %r13, %r13            # byte offset j*8 within the row
	movq %rdi, %r14            # remaining columns
	movq %rdx, %r15            # pointer into current row of A

.Lcol_loop4:
	cmpq $4, %r14
	jl .Lcol_tail

	vmovupd (%r15), %ymm0              # a = A[i][j..j+3]
	vmulpd %ymm0, %ymm1, %ymm2         # a * r[i]
	vaddpd (%rcx,%r13), %ymm2, %ymm3
	vmovupd %ymm3, (%rcx,%r13)         # s[j..j+3] += a * r[i]

	vmovupd (%r9,%r13), %ymm4          # p[j..j+3]
	vmulpd %ymm0, %ymm4, %ymm5         # a * p[j]
	vextractf128 $1, %ymm5, %xmm6
	vaddpd %xmm6, %xmm5, %xmm5
	vhaddpd %xmm5, %xmm5, %xmm5        # xmm5[0] = sum of the 4 products

	vaddsd (%r8,%r12,8), %xmm5, %xmm7
	vmovsd %xmm7, (%r8,%r12,8)         # q[i] += dot4

	addq $32, %r13
	addq $32, %r15
	subq $4, %r14
	jmp .Lcol_loop4

.Lcol_tail:
	testq %r14, %r14
	jz .Lrow_done

.Ltail_loop:
	vmovsd (%r15), %xmm0               # a = A[i][j]
	vmulsd %xmm0, %xmm1, %xmm2         # a * r[i]   (xmm1[0] = r[i])
	vaddsd (%rcx,%r13), %xmm2, %xmm3
	vmovsd %xmm3, (%rcx,%r13)

	vmulsd (%r9,%r13), %xmm0, %xmm4    # a * p[j]
	vaddsd (%r8,%r12,8), %xmm4, %xmm5
	vmovsd %xmm5, (%r8,%r12,8)

	addq $8, %r13
	addq $8, %r15
	decq %r14
	jnz .Ltail_loop

.Lrow_done:
	# Advance A to the next row: A += m
	leaq (%rdx,%rdi,8), %rdx

	incq %r12
	cmpq %rsi, %r12
	jb .Lrow_loop

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
