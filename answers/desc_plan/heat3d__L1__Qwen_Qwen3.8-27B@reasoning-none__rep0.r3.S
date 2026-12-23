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
	
	# Load constants
	# 0.125 in xmm0
	movsd .Lc0125, %xmm0
	# 6.0 in xmm1
	movsd .Lc6, %xmm1
	# Broadcast 0.125 to ymm
	vmovddup %xmm0, %ymm0
	# Broadcast 6.0 to ymm
	vmovddup %xmm1, %ymm1
	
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

	# Pointers for current k
	# We need offsets relative to rbp (A[i][j][0]) and rcx (B[i][j][0])
	# center = k * 8
	movq %rax, %rdx
	shlq $3, %rdx       # rdx = k * 8
	
	leaq (%rbp,%rdx), %rax   # rax = &A[i][j][k]
	leaq (%rcx,%rdx), %rsi   # rsi = &B[i][j][k]
	
	# Load neighbors
	# Center: A[i][j][k]
	movsd (%rax), %xmm2
	
	# k+1: A[i][j][k+1]
	movsd 8(%rax), %xmm3
	# k-1: A[i][j][k-1]
	movsd -8(%rax), %xmm4
	
	# j+1: A[i][j+1][k] = rbp + (j+1)*stride_j + k*8 = rbp + stride_j + k*8
	leaq (%rbp,%r13,%rdx,8), %xmm5   # This won't work for xmm load
	# Let me use explicit pointer arithmetic
	# j+1 offset: (j+1)*stride_j + k*8 = stride_j + j*stride_j + k*8 = stride_j + (rbp - A_i + A_i) 
	# Actually: &A[i][j+1][k] = A_i + (j+1)*stride_j + k*8 = A_i + j*stride_j + stride_j + k*8 = rbp + stride_j + k*8
	# rbp = A_i + j*stride_j, so &A[i][j+1][k] = rbp + stride_j + k*8
	# We have k*8 in rdx before we overwrote it... let me recompute
	# Actually, let me store k*8 in a different register
	
	# Let me redo this more carefully
	jmp .Lk_end_p1  # placeholder, will fix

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

	jmp .Lk_end_p2  # placeholder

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
