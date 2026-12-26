	.globl histogram

histogram:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save original pointers (we can use r12-r15? No, they're callee-saved.
	# Use stack to save rsi and rcx's original values.)

	push %rsi
	push %rcx		# save hist base

	# Part 1: Zero memory (using %rcx as pointer, %rdx as counter)
	mov %rdx, %r8
	xor %eax, %eax

	# Check alignment
	test $31, %rcx
	jnz .Lscalar_zero

	cmp $8, %r8
	jb .Lscalar_zero

	vpxor %ymm0, %ymm0, %ymm0

.Lavx_zero:
	vmovdqu %ymm0, (%rcx)
	add $32, %rcx
	sub $8, %r8
	cmp $8, %r8
	jge .Lavx_zero

.Lscalar_zero:
	cmp $0, %r8
	je .Lcontinue_calc
	xor %eax, %eax
.Lscalar_zero_loop:
	mov %rax, (%rcx)
	add $8, %rcx
	sub $1, %r8
	jnz .Lscalar_zero_loop

.Lcontinue_calc:
	# Restore rsi (data) and rcx (hist base)
	pop %rcx
	pop %rsi

	mov %rdi, %r8		# r8 = n

	cmp $1, %r8
	jl .Ldone

	.p2align 4
.Lmain_loop:
	mov (%rsi), %rax
	incq (%rcx,%rax,8)
	add $8, %rsi
	sub $1, %r8
	jnz .Lmain_loop

.Ldone:
	ret
