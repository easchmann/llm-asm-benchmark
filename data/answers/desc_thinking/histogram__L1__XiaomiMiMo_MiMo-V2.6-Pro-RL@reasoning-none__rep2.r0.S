	.intel_syntax noprefix
	
	.globl histogram

histogram:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist
	
	# Part 1: Zero memory
	mov r8, rdx
	xor eax, eax
	
	# Check alignment 32 bytes
	test rcx, 31
	jnz .Lscalar_zero

	cmp r8, 8
	jb .Lscalar_zero
	
	vpxor ymm0, ymm0, ymm0

.Lavx_zero:
	vmovdqu [rcx], ymm0
	add rcx, 32
	sub r8, 8
	cmp r8, 8
	jge .Lavx_zero

.Lscalar_zero:
	cmp r8, 0
	je .Lcontinue_calc
	xor eax, eax
.Lscalar_zero_loop:
	mov [rcx], rax
	add rcx, 8
	sub r8, 1
	jnz .Lscalar_zero_loop

.Lcontinue_calc:
	# Part 2: Compute Histogram
	mov r8, rdi
	
	# Unroll loop 2x
	cmp r8, 2
	jb .Lsingle_loop

	.p2align 4
.Lmain_loop:
	mov rax, [rsi]
	inc qword ptr [rcx + rax*8]
	add rsi, 8
	sub r8, 1
	jnz .Lmain_loop
	ret

.Lsingle_loop:
	cmp r8, 0
	je .Ldone
	mov rax, [rsi]
	inc qword ptr [rcx + rax*8]
.Ldone:
	ret
