	.text
	.globl jacobi1d
	.type jacobi1d, @function

jacobi1d:
	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B
	
	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Check if n < 3 or tsteps < 1
	cmp $3, %rsi
	jl .exit
	cmp $1, %rdi
	jl .exit
	
	mov %rdi, %r12	# r12 = tsteps
	mov %rsi, %r13	# r13 = n
	mov %rdx, %r14	# r14 = A
	mov %rcx, %r15	# r15 = B
	
	# Outer loop: for each time step
.tstep_loop:
	cmp $0, %r12
	jle .exit
	
	# First phase: compute B from A
	# B_i = (A_{i-1} + A_i + A_{i+1}) / 3 for 1 <= i <= n-2
	mov $1, %rbx	# i = 1
	
.compute_B_loop:
	cmp %r13, %rbx
	jge .compute_A_phase
	cmp $1, %rbx
	jl .compute_A_phase
	
	# Load A[i-1], A[i], A[i+1]
	mov %rbx, %rax
	sub $1, %rax
	movsd (%r14,%rax,8), %xmm0	# A[i-1]
	
	movsd (%r14,%rbx,8), %xmm1	# A[i]
	
	mov %rbx, %rax
	add $1, %rax
	movsd (%r14,%rax,8), %xmm2	# A[i+1]
	
	# Compute (A[i-1] + A[i] + A[i+1]) / 3
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	
	movsd .div3(%rip), %xmm3
	mulsd %xmm3, %xmm0
	
	# Store in B[i]
	movsd %xmm0, (%r15,%rbx,8)
	
	inc %rbx
	jmp .compute_B_loop
	
.compute_A_phase:
	# Second phase: compute A from B
	# A_i = (B_{i-1} + B_i + B_{i+1}) / 3 for 1 <= i <= n-2
	mov $1, %rbx	# i = 1
	
.compute_A_loop:
	cmp %r13, %rbx
	jge .next_tstep
	cmp $1, %rbx
	jl .next_tstep
	
	# Load B[i-1], B[i], B[i+1]
	mov %rbx, %rax
	sub $1, %rax
	movsd (%r15,%rax,8), %xmm0	# B[i-1]
	
	movsd (%r15,%rbx,8), %xmm1	# B[i]
	
	mov %rbx, %rax
	add $1, %rax
	movsd (%r15,%rax,8), %xmm2	# B[i+1]
	
	# Compute (B[i-1] + B[i] + B[i+1]) / 3
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	
	movsd .div3(%rip), %xmm3
	mulsd %xmm3, %xmm0
	
	# Store in A[i]
	movsd %xmm0, (%r14,%rbx,8)
	
	inc %rbx
	jmp .compute_A_loop
	
.next_tstep:
	dec %r12
	jmp .tstep_loop
	
.exit:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.section .rodata
	.align 8
.div3:
	.double 0.3333333333333333
