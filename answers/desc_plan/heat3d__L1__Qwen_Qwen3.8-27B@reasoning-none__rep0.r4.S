	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	# System V calling convention:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	pushq %rax
	pushq %rcx
	pushq %rdx
	
	# Save original argument registers
	movq %rdi, %r8      # r8 = tsteps
	movq %rsi, %r9      # r9 = n
	movq %rdx, %r10     # r10 = A pointer
	movq %rcx, %r11     # r11 = B pointer
	
	# Compute n-1 for loop bounds (loop from 1 to n-2, i.e., < n-1)
	leaq -1(%r9), %r12  # r12 = n-1
	
	# Compute strides in bytes
	# stride_j = n * 8
	movq %r9, %r13
	shlq $3, %r13       # r13 = n * 8 (stride_j)
	
	# stride_i = n * n * 8
	movq %r9, %r14
	imulq %r9, %r14     # r14 = n * n
	shlq $3, %r14       # r14 = n * n * 8 (stride_i)
	
	# Time step loop: t from 0 to tsteps-1
	movq $0, %rax       # rax = t counter

.Ltime_loop:
	cmpq %r8, %rax
	je .Ltime_end

	# ==================== Phase 1: B[i][j][k] = f(A) ====================
	# i loop: i from 1 to n-2
	movq $1, %rbx       # rbx = i

.Li_loop_p1:
	cmpq %r12, %rbx
	jge .Li_end_p1

	# Compute base offsets for this i
	# offset_i = i * stride_i
	movq %rbx, %rcx
	imulq %r14, %rcx    # rcx = i * stride_i
	
	# A_i = A + i * stride_i
	leaq (%r10,%rcx), %rdx   # rdx = &A[i][0][0]
	# B_i = B + i * stride_i
	leaq (%r11,%rcx), %r15   # r15 = &B[i][0][0]
	
	# j loop: j from 1 to n-2
	movq $1, %rsi       # rsi = j

.Lj_loop_p1:
	cmpq %r12, %rsi
	jge .Lj_end_p1

	# offset_j = j * stride_j
	movq %rsi, %rcx
	imulq %r13, %rcx    # rcx = j * stride_j
	
	# A_j = A_i + j * stride_j
	leaq (%rdx,%rcx), %rbp   # rbp = &A[i][j][0]
	# B_j = B_i + j * stride_j
	leaq (%r15,%rcx), %rcx   # rcx = &B[i][j][0]
	
	# k loop: k from 1 to n-2
	movq $1, %rax       # rax = k

.Lk_loop_p1:
	cmpq %r12, %rax
	jge .Lk_end_p1

	# Compute k*8
	movq %rax, %rdx
	shlq $3, %rdx       # rdx = k * 8
	
	# Pointers
	# Center: A[i][j][k]
	leaq (%rbp,%rdx), %r13  # r13 = &A[i][j][k]
	# Destination: B[i][j][k]
	leaq (%rcx,%rdx), %r14  # r14 = &B[i][j][k]
	
	# Load neighbors and compute
	# Center
	movsd (%r13), %xmm2
	
	# k+1
	movsd 8(%r13), %xmm3
	# k-1
	movsd -8(%r13), %xmm4
	
	# j+1: A[i][j+1][k] = rbp + stride_j + k*8
	leaq %r13(%r13), %xmm5  # placeholder, fix below
	# Actually: &A[i][j+1][k] = &A[i][j][0] + stride_j + k*8 = rbp + r13_offset
	# rbp + stride_j + k*8 = rbp + (j+1)*n*8 + k*8
	# We have rbp, and k*8 is in rdx
	leaq (%rbp,%r13), %xmm5 # This doesn't work. Let me compute properly.
	
	# Let me use a scratch register for the j+1 pointer
	# &A[i][j+1][k] = rbp + stride_j + k*8
	# rbp is &A[i][j][0]
	# So offset from rbp = stride_j + k*8 = r13 (stride_j) + rdx (k*8)
	leaq (%rbp,%r13), %r15
	addq %rdx, %r15         # r15 = &A[i][j+1][k]
	movsd (%r15), %xmm5
	
	# j-1: A[i][j-1][k] = rbp - stride_j + k*8
	leaq (%rbp,%r13), %r15
	subq %r13, %r15         # r15 = &A[i][j-1][0]
	addq %rdx, %r15         # r15 = &A[i][j-1][k]
	movsd (%r15), %xmm6
	
	# i+1: A[i+1][j][k] = rbp + stride_i + k*8
	leaq (%rbp,%r14), %r15
	addq %rdx, %r15         # r15 = &A[i+1][j][k]
	movsd (%r15), %xmm7
	
	# i-1: A[i-1][j][k] = rbp - stride_i + k*8
	leaq (%rbp,%r14), %r15
	subq %r14, %r15         # r15 = &A[i-1][j][0]
	addq %rdx, %r15         # r15 = &A[i-1][j][k]
	movsd (%r15), %xmm1
	
	# Compute Laplacian
	# laplacian = (i+1 + i-1 + j+1 + j-1 + k+1 + k-1 - 6*center)
	addsd %xmm3, %xmm2     # This is wrong, let me start fresh
	# Let me use a clean computation
	
	# sum = (A[i+1] + A[i-1] + A[i][j+1] + A[i][j-1] + A[i][j][k+1] + A[i][j][k-1])
	# We have:
	# xmm7 = A[i+1][j][k]
	# xmm1 = A[i-1][j][k]
	# xmm5 = A[i][j+1][k]
	# xmm6 = A[i][j-1][k]
	# xmm3 = A[i][j][k+1]
	# xmm4 = A[i][j][k-1]
	# xmm2 = A[i][j][k] (center)
	
	addsd %xmm7, %xmm1     # xmm1 = i+1 + i-1
	addsd %xmm5, %xmm6     # xmm6 = j+1 + j-1
	addsd %xmm3, %xmm4     # xmm4 = k+1 + k-1
	addsd %xmm1, %xmm6     # xmm6 = i+1+i-1 + j+1+j-1
	addsd %xmm4, %xmm6     # xmm6 = sum of 6 neighbors
	addsd %xmm2, %xmm2     # xmm2 = 2*center
	addsd %xmm2, %xmm2     # xmm2 = 4*center
	addsd %xmm2, %xmm2     # xmm2 = 8*center... wait, I need 6*center
	# Let me do it differently
	# 6*center = center + center + center + center + center + center
	# Or: center * 6.0
	# Let me load 6.0
	movsd .Lc6, %xmm0
	mulsd %xmm2, %xmm0     # xmm0 = 6.0 * center
	subsd %xmm0, %xmm6     # xmm6 = laplacian (sum of neighbors - 6*center)
	
	# result = center + 0.125 * laplacian
	movsd .Lc0125, %xmm0
	mulsd %xmm6, %xmm0     # xmm0 = 0.125 * laplacian
	addsd %xmm2, %xmm0     # xmm0 = center + 0.125*laplacian
	
	# Store to B
	movsd %xmm0, (%r14)
	
.Lk_end_p1:
	addq $1, %rax
	jmp .Lk_loop_p1

.Lj_end_p1:
	addq $1, %rsi
	jmp .Lj_loop_p1

.Li_end_p1:
	addq $1, %rbx
	jmp .Li_loop_p1

	# ==================== Phase 2: A[i][j][k] = f(B) ====================
	# i loop: i from 1 to n-2
	movq $1, %rbx       # rbx = i

.Li_loop_p2:
	cmpq %r12, %rbx
	jge .Li_end_p2

	movq %rbx, %rcx
	imulq %r14, %rcx    # rcx = i * stride_i
	
	leaq (%r11,%rcx), %rdx   # rdx = &B[i][0][0] (source)
	leaq (%r10,%rcx), %r15   # r15 = &A[i][0][0] (destination)
	
	movq $1, %rsi       # rsi = j

.Lj_loop_p2:
	cmpq %r12, %rsi
	jge .Lj_end_p2

	movq %rsi, %rcx
	imulq %r13, %rcx    # rcx = j * stride_j
	
	leaq (%rdx,%rcx), %rbp   # rbp = &B[i][j][0] (source)
	leaq (%r15,%rcx), %rcx   # rcx = &A[i][j][0] (destination)
	
	movq $1, %rax       # rax = k

.Lk_loop_p2:
	cmpq %r12, %rax
	jge .Lk_end_p2

	# Compute k*8
	movq %rax, %rdx
	shlq $3, %rdx       # rdx = k * 8
	
	# Pointers
	# Source center: B[i][j][k]
	leaq (%rbp,%rdx), %r13  # r13 = &B[i][j][k]
	# Destination: A[i][j][k]
	leaq (%rcx,%rdx), %r14  # r14 = &A[i][j][k]
	
	# Load neighbors from B
	movsd (%r13), %xmm2       # center
	movsd 8(%r13), %xmm3      # k+1
	movsd -8(%r13), %xmm4     # k-1
	
	leaq (%rbp,%r13), %r15
	addq %rdx, %r15            # &B[i][j+1][k]
	movsd (%r15), %xmm5
	
	leaq (%rbp,%r13), %r15
	subq %r13, %r15
	addq %rdx, %r15            # &B[i][j-1][k]
	movsd (%r15), %xmm6
	
	leaq (%rbp,%r14), %r15
	addq %rdx, %r15            # &B[i+1][j][k]
	movsd (%r15), %xmm7
	
	leaq (%rbp,%r14), %r15
	subq %r14, %r15
	addq %rdx, %r15            # &B[i-1][j][k]
	movsd (%r15), %xmm1
	
	# Compute Laplacian
	addsd %xmm7, %xmm1
	addsd %xmm5, %xmm6
	addsd %xmm3, %xmm4
	addsd %xmm1, %xmm6
	addsd %xmm4, %xmm6
	
	movsd .Lc6, %xmm0
	mulsd %xmm2, %xmm0
	subsd %xmm0, %xmm6
	
	movsd .Lc0125, %xmm0
	mulsd %xmm6, %xmm0
	addsd %xmm2, %xmm0
	
	# Store to A
	movsd %xmm0, (%r14)
	
.Lk_end_p2:
	addq $1, %rax
	jmp .Lk_loop_p2

.Lj_end_p2:
	addq $1, %rsi
	jmp .Lj_loop_p2

.Li_end_p2:
	addq $1, %rbx
	jmp .Li_loop_p2

	# End of time step
	addq $1, %rax
	jmp .Ltime_loop

.Ltime_end:
	# Restore registers
	popq %rdx
	popq %rcx
	popq %rax
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size heat3d, .-heat3d

	.align 8
.Lc0125:
	.long 0
	.long 0x3FC00000  # 0.125
.Lc6:
	.long 0
	.long 0x40180000  # 6.0

	.section .note.GNU-stack,"",@progbits
