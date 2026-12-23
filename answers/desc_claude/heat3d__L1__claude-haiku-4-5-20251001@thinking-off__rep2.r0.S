.globl heat3d
.text

heat3d:
	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A (pointer)
	# rcx = B (pointer)
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $16, %rsp
	
	# Save parameters
	mov %rdi, %r12	# tsteps
	mov %rsi, %r13	# n
	mov %rdx, %r14	# A
	mov %rcx, %r15	# B
	
	# Handle case where n < 3 or tsteps < 1
	cmp $3, %r13
	jl .done
	cmp $1, %r12
	jl .done
	
	# Precompute n squared for faster indexing
	mov %r13, %rax
	imul %r13, %rax
	mov %rax, -8(%rbp)	# n_squared
	
	# Main timestep loop
	xor %r8, %r8		# tstep counter
.tstep_loop:
	cmp %r12, %r8
	jge .tsteps_done
	
	# First pass: compute B from A
	# Iterate over i from 1 to n-2
	mov $1, %r9		# i
.i_loop_1:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r9
	jg .i_loop_1_done
	
	# Iterate over j from 1 to n-2
	mov $1, %r10	# j
.j_loop_1:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r10
	jg .j_loop_1_done
	
	# Iterate over k from 1 to n-2
	mov $1, %r11	# k
.k_loop_1:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r11
	jg .k_loop_1_done
	
	# Calculate indices for A array
	# Current point (i,j,k): ((i*n+j)*n+k)
	mov %r9, %rax
	imul %r13, %rax
	add %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	
	# Load A[i][j][k]
	movsd (%r14, %rax, 8), %xmm0
	
	# Compute index for neighbors
	mov %r9, %rbx
	imul %r13, %rbx
	add %r10, %rbx
	imul %r13, %rbx
	
	# Load neighbors
	movsd (%r14, %rbx, 8), %xmm1	# A[i][j][k-1]
	mov %r11, %rcx
	add $1, %rcx
	movsd (%r14, %rbx, 8*4), %xmm2	# placeholder - will load A[i][j][k+1]
	
	# Load A[i][j][k-1]
	mov %rbx, %rcx
	add %r11, %rcx
	sub $1, %rcx
	movsd (%r14, %rcx, 8), %xmm1
	
	# Load A[i][j][k+1]
	mov %rbx, %rcx
	add %r11, %rcx
	add $1, %rcx
	movsd (%r14, %rcx, 8), %xmm2
	
	# Load A[i][j-1][k]
	mov %r9, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	sub $1, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r14, %rcx, 8), %xmm3
	
	# Load A[i][j+1][k]
	mov %r9, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	add $1, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r14, %rcx, 8), %xmm4
	
	# Load A[i-1][j][k]
	mov %r9, %rcx
	sub $1, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r14, %rcx, 8), %xmm5
	
	# Load A[i+1][j][k]
	mov %r9, %rcx
	add $1, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r14, %rcx, 8), %xmm6
	
	# Compute: xmm0 + 0.125 * ((xmm6 - 2*xmm0 + xmm5) + (xmm4 - 2*xmm0 + xmm3) + (xmm2 - 2*xmm0 + xmm1))
	movsd .LC0(%rip), %xmm7	# 0.125
	
	# (xmm6 - 2*xmm0 + xmm5)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm6, %xmm9
	subsd %xmm8, %xmm9
	addsd %xmm5, %xmm9
	
	# (xmm4 - 2*xmm0 + xmm3)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm4, %xmm10
	subsd %xmm8, %xmm10
	addsd %xmm3, %xmm10
	
	# (xmm2 - 2*xmm0 + xmm1)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm2, %xmm11
	subsd %xmm8, %xmm11
	addsd %xmm1, %xmm11
	
	# Sum all three
	addsd %xmm10, %xmm9
	addsd %xmm11, %xmm9
	
	# Multiply by 0.125
	mulsd %xmm7, %xmm9
	
	# Add to center
	addsd %xmm0, %xmm9
	
	# Store in B[i][j][k]
	mov %r9, %rax
	imul %r13, %rax
	add %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	movsd %xmm9, (%r15, %rax, 8)
	
	# Increment k
	add $1, %r11
	jmp .k_loop_1
	
.k_loop_1_done:
	add $1, %r10
	jmp .j_loop_1
	
.j_loop_1_done:
	add $1, %r9
	jmp .i_loop_1
	
.i_loop_1_done:
	# Second pass: compute A from B
	mov $1, %r9		# i
.i_loop_2:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r9
	jg .i_loop_2_done
	
	mov $1, %r10	# j
.j_loop_2:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r10
	jg .j_loop_2_done
	
	mov $1, %r11	# k
.k_loop_2:
	mov %r13, %rax
	sub $2, %rax
	cmp %rax, %r11
	jg .k_loop_2_done
	
	# Calculate index for current point
	mov %r9, %rax
	imul %r13, %rax
	add %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	
	# Load B[i][j][k]
	movsd (%r15, %rax, 8), %xmm0
	
	# Base index for j,k
	mov %r9, %rbx
	imul %r13, %rbx
	add %r10, %rbx
	imul %r13, %rbx
	
	# Load neighbors from B
	mov %rbx, %rcx
	add %r11, %rcx
	sub $1, %rcx
	movsd (%r15, %rcx, 8), %xmm1	# B[i][j][k-1]
	
	mov %rbx, %rcx
	add %r11, %rcx
	add $1, %rcx
	movsd (%r15, %rcx, 8), %xmm2	# B[i][j][k+1]
	
	mov %r9, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	sub $1, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r15, %rcx, 8), %xmm3	# B[i][j-1][k]
	
	mov %r9, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	add $1, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r15, %rcx, 8), %xmm4	# B[i][j+1][k]
	
	mov %r9, %rcx
	sub $1, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r15, %rcx, 8), %xmm5	# B[i-1][j][k]
	
	mov %r9, %rcx
	add $1, %rcx
	imul %r13, %rcx
	add %r10, %rcx
	imul %r13, %rcx
	add %r11, %rcx
	movsd (%r15, %rcx, 8), %xmm6	# B[i+1][j][k]
	
	movsd .LC0(%rip), %xmm7	# 0.125
	
	# (xmm6 - 2*xmm0 + xmm5)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm6, %xmm9
	subsd %xmm8, %xmm9
	addsd %xmm5, %xmm9
	
	# (xmm4 - 2*xmm0 + xmm3)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm4, %xmm10
	subsd %xmm8, %xmm10
	addsd %xmm3, %xmm10
	
	# (xmm2 - 2*xmm0 + xmm1)
	movsd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movsd %xmm2, %xmm11
	subsd %xmm8, %xmm11
	addsd %xmm1, %xmm11
	
	addsd %xmm10, %xmm9
	addsd %xmm11, %xmm9
	mulsd %xmm7, %xmm9
	addsd %xmm0, %xmm9
	
	# Store in A[i][j][k]
	mov %r9, %rax
	imul %r13, %rax
	add %r10, %rax
	imul %r13, %rax
	add %r11, %rax
	movsd %xmm9, (%r14, %rax, 8)
	
	add $1, %r11
	jmp .k_loop_2
	
.k_loop_2_done:
	add $1, %r10
	jmp .j_loop_2
	
.j_loop_2_done:
	add $1, %r9
	jmp .i_loop_2
	
.i_loop_2_done:
	add $1, %r8
	jmp .tstep_loop
	
.tsteps_done:
.done:
	add $16, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

.section .data
.LC0: .double 0.125
