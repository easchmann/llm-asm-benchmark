	.globl trmm
	.text

trmm:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	# Arguments:
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rdx = A
	# rcx = B
	
	movq %rdi, %rbp          # m
	movq %rsi, %r12          # n
	
	# Loop over i = 0 .. m-1
	xorq %r13, %r13          # i = 0
.Li_loop:
	cmpq %rbp, %r13
	jge .Ldone
	
	# Loop over j = 0 .. n-1
	xorq %r14, %r14          # j = 0
.Lj_loop:
	cmpq %r12, %r14
	jge .Lnext_i
	
	# Compute address of B[i*n + j]
	imulq %r12, %r13, %rax   # rax = i * n
	addq %r14, %rax          # + j
	leaq (%rcx,%rax,8), %r15 # r15 = &B[i*n+j]
	
	# B[i*n+j] element, load original value
	movsd (%r15), %xmm1      # xmm1 = B[i*n+j]
	
	# Loop k = i+1 .. m-1
	leaq 1(%r13), %rbx       # k = i+1
.Lk_loop:
	cmpq %rbp, %rbx
	jge .Lscale
	
	# A[k*m + i] index
	imulq %rbp, %rbx, %rax   # rax = k * m
	addq %r13, %rax          # + i
	movsd (%rdx,%rax,8), %xmm2   # xmm2 = A[k*m + i]
	
	# B[k*n + j] index
	imulq %r12, %rbx, %rax   # rax = k * n
	addq %r14, %rax          # + j
	movsd (%rcx,%rax,8), %xmm3   # xmm3 = B[k*n+j]
	
	# B[i*n+j] += A[k*m+i] * B[k*n+j]
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	
	incq %rbx
	jmp .Lk_loop
	
.Lscale:
	# B[i*n+j] = alpha * B[i*n+j]
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%r15)
	
	incq %r14
	jmp .Lj_loop
	
.Lnext_i:
	incq %r13
	jmp .Li_loop
	
.Ldone:
	# Restore registers
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
