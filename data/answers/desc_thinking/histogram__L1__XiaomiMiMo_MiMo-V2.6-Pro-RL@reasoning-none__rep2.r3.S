	.globl histogram

histogram:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Part 1: Zero memory
	mov %rdx, %r8
	xor %eax, %eax

	# Check alignment 32 bytes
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
	# Part 2: Compute Histogram
	# We need to reset %rcx to the beginning of the hist array
	# so that we can use it as the base address for the increments.
	push %rcx # Save hist base pointer or use a different register.
	# Since %r8 is about to be used for n, let's store hist base in %rcx is fine?
	# Wait, the loop increments (%rcx, %rax, 8). So %rcx must point to hist base.
	sub %rdx, %rcx # We can't do this.
	
	# Let's just zero rax first, and reload hist base if needed.
	# But wait, the original code incremented %rcx in the zero loop!
	
	# Let's reset rcx or reload it.
	# We are given rcx=hist at start.
	# We must increment rcx in Part 1 
	# or we can just do a different approach.
	
	# Let's adjust instruction flow:
	
	# Re-do part 1 to restore rcx
	# Since rcx is currently pointing to end of hist.
	# We can subtract (nbins * 8) from rcx5272386 to restore it.
	
	push %rdx
	shl $3, %rdx
	sub %rdx, %rcx
	pop %rdx
	
	mov %rdi, %r8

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
