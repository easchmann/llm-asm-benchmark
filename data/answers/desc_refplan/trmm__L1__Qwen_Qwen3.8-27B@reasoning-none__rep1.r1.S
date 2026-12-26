	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments (System V):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = B
	# xmm0 = alpha

	pushq %rbx
	pushq %r12

	# Save m in r11 for later comparison (we'll overwrite rdi? No, rdi stays m)
	# Actually, let's keep m in r11 to avoid clobbering arguments if needed, 
	# but we need n in rsi too. Let's use specific registers.
	
	# r11 = m
	movq %rdi, %r11
	# r12 = n & -4 (number of elements in vector part)
	# rsi = n
	movq %rsi, %r12
	andq $-4, %r12
	
	# r13 = i (row index)
	movq $0, %r13
	
	# We need alpha in a register we won't clobber during the k-loop inner part
	# or we reload it. Let's keep alpha in xmm1? No, we'll use ymm registers.
	# Let's put alpha in ymm1 initially? 
	# Actually, the plan said ymm0 holds alpha. Let's broadcast alpha to ymm1 and keep it there?
	# But we modify ymm2, ymm3, ymm4. 
	# Let's use ymm1 for alpha.
	vbroadcastsd %xmm0, %ymm1
	
.Lrow_loop:
	cmpq %r11, %r13
	jge .Ldone

	# r8 = pointer to row i of B
	movq %r13, %rax
	mulq %rsi
	shlq $3, %rax
	addq %rcx, %r8
	
	# k loop: k from i+1 to m-1
	movq %r13, %r11
	addq $1, %r11  # Wait, r11 holds m. Let's use a different register for k.
	# Let's use r10 for k? No, r10 was planned for B[k].
	# Let's use r14 for k? r14 is caller saved. 
	# Let's use r11 for m, so we can't use it for k.
	# Let's use r9 for k?
	# Plan said: r9 is row index i, r11 is k.
	# My current: r13 is i. Let's stick to r13 = i.
	# Let's use r10 for k index?
	# And r11 for pointer to B[k]?
	
	# Let's re-assign to avoid confusion.
	# r13 = i
	# r10 = k
	# r11 = m (saved)
	# r8 = &B[i]
	# r9 = &B[k]
	# rax = &A[k][i]
	
	movq %r13, %r10
	addq $1, %r10
	
.Lk_loop:
	cmpq %r11, %r10
	jge .Lk_done
	
	# r9 = &B[k] = B + 8*n*k
	movq %r10, %rax
	mulq %rsi
	shlq $3, %rax
	addq %rcx, %r9
	
	# rax = &A[k][i] = A + 8*(k*m + i)
	movq %r10, %rax
	mulq %r11
	addq %r13
	shlq $3, %rax
	addq %rdx, %rax
	
	# Load A[k][i]
	movsd (%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2
	
	# Vector part for j
	movq $0, %rbx
	
.Lj_vec:
	cmpq %r12, %rbx
	jge .Lj_scalar
	
	# r9 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r9, %rax
	vmovupd (%rax), %ymm3
	
	# r8 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	vmovupd (%rax), %ymm4
	
	# ymm4 += ymm2 * ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rax)
	
	addq $4, %rbx
	jmp .Lj_vec
	
.Lj_scalar:
	cmpq %rsi, %rbx
	jge .Lk_next_k
	
	# r9 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r9, %rax
	movsd (%rax), %xmm3
	
	# r8 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	movsd (%rax), %xmm4
	
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm4
	movsd %xmm4, (%rax)
	
	addq $1, %rbx
	jmp .Lj_scalar
	
.Lk_next_k:
	addq $1, %r10
	jmp .Lk_loop

.Lk_done:
	# Scale row i by alpha (ymm1)
	movq $0, %rbx
	
.Lscale_vec:
	cmpq %r12, %rbx
	jge .Lscale_scalar
	
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	vmovupd (%rax), %ymm3
	vmulpd %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, (%rax)
	
	addq $4, %rbx
	jmp .Lscale_vec
	
.Lscale_scalar:
	cmpq %rsi, %rbx
	jge .Lrow_next_i
	
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	movsd (%rax), %xmm3
	vmulsd %xmm1, %xmm3, %xmm3
	movsd %xmm3, (%rax)
	
	addq $1, %rbx
	jmp .Lscale_scalar
	
.Lrow_next_i:
	addq $1, %r13
	jmp .Lrow_loop

.Ldone:
	vzeroupper
	popl %r12
	popl %rbx
	ret

	.size trmm, .-trmm
