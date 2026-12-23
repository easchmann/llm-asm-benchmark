	.globl histogram

histogram:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	push %r12
	push %r13
	push %r14

	mov %rdi, %r12		# r12 = n
	mov %rsi, %r13		# r13 = data
	mov %rcx, %r14		# r14 = hist

	# Part 1: Zero hist[0..nbins-1]
	mov %rcx, %rdi		# rdi = hist ptr (running)
	xor %eax, %eax

	cmp $4, %rdx
	jb .Lzero_scalar

.Lzero_avx:
	vpxor %ymm0, %ymm0, %ymm0

.Lzero_avx_loop:
	vmovdqu %ymm0, (%rdi)
	add $32, %rdi
	sub $4, %rdx
	cmp $4, %rdx
	jae .Lzero_avx_loop

.Lzero_scalar:
	test %rdx, %rdx
	jz .Lzero_done

.Lzero_scalar_loop:
	movq $0, (%rdi)
	add $8, %rdi
	sub $1, %rdx
	jnz .Lzero_scalar_loop

.Lzero_done:

	# Part 2: Histogram count
	test %r12, %r12
	jz .Ldone

	mov %r13, %rsi		# rsi = data (running)
	mov %r14, %rcx		# rcx = hist base

	.p2align 4
.Lmain_loop:
	mov (%rsi), %rax
	incq (%rcx,%rax,8)
	add $8, %rsi
	sub $1, %r12
	jnz .Lmain_loop

.Ldone:
	pop %r14
	pop %r13
	pop %r12
	ret
