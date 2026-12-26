	.text
	.globl bicg
	.type bicg, @function
bicg:
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq 32(%rsp), %r10        # r
	
	# Zero s (m doubles)
	movq %rcx, %r11
	movq %rdi, %rbx
	vpxor %xmm15, %xmm15, %xmm15
.Lzero_s:
	vmovsd %xmm15, (%r11)
	addq $8, %r11
	decq %rbx
	jnz .Lzero_s

	# Zero q (n doubles)
	movq %r8, %r11
	movq %rsi, %rbx
.Lzero_q:
	vmovsd %xmm15, (%r11)
	addq $8, %r11
	decq %rbx
	jnz .Lzero_q

	movq %rdi, %rbx
	shlq $3, %rbx               # rbx = m*8 (row stride in bytes)
	xorq %r11, %r11             # i
	xorq %r13, %r13             # byte offset of row i

.Lrow_loop:
	leaq (%r13,%rdx), %r12     # &A[i][0]
	vmovsd (%r10,%r11,8), %xmm1  # xmm1 = r[i], preserved across inner loop

	xorq %r14, %r14
.Lcol_loop:
	vmovsd (%r12,%r14,8), %xmm0     # A[i][j]
	
	vmovsd (%r9,%r14,8), %xmm2      # p[j]
	vmulsd %xmm2, %xmm0, %xmm3
	vmovsd (%r8,%r11,8), %xmm4
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, (%r8,%r11,8)

	vmulsd %xmm1, %xmm0, %xmm5
	vmovsd (%rcx,%r14,8), %xmm6
	vaddsd %xmm5, %xmm6, %xmm6
	vmovsd %xmm6, (%rcx,%r14,8)

	incq %r14
	cmpq %rdi, %r14
	jb .Lcol_loop

	addq %rbx, %r13
	incq %r11
	cmpq %rsi, %r11
	jb .Lrow_loop

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
