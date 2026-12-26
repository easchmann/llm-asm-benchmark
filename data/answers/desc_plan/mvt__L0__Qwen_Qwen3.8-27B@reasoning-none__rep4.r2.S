	.section .text
	.globl mvt
	.type mvt, @function
mvt:
	# Arguments (System V, x86-64):
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up stack frame
	movq %rsp, %rbp

	# Save arguments into callee-saved registers
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# r11 = y2 (volatile, but safe to use since we're in our function)
	# rbx = A
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = x1
	movq %rdx, %r14   # r14 = x2
	movq %rcx, %r15   # r15 = y1
	movq %r8, %r11    # r11 = y2
	movq %r9, %rbx    # rbx = A

	# ===== Phase 1: x1[i] += sum_j A[i*n+j] * y1[j] =====
	# for i = 0 to n-1:
	#   acc = x1[i]
	#   for j = 0 to n-1:
	#     acc += A[i*n+j] * y1[j]
	#   x1[i] = acc

	movq $0, %r10   # r10 = i (outer loop)
phase1_loop_i:
	cmpq %r12, %r10
	je phase1_done

	# Load x1[i] into xmm0
	movq %r10, %rax
	shlq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0

	# Inner loop over j, processing 4 at a time
	movq $0, %rax   # rax = j (inner loop)
	# Precompute base addresses for vectorized loop
	# A_row_base = A + i*n*8
	movq %r10, %rdx
	imulq %r12, %rdx
	shlq $3, %rdx
	addq %rbx, %rdx   # rdx = A_row_base (will be modified, so save it)
	movq %rdx, %r8    # r8 = A_row_base (using r8 as temp since we saved y2 to r11)
	# y1 base is r15

phase1_loop_j:
	cmpq %r12, %rax
	je phase1_tail_check

	# Check if we can process 4 more elements
	movq %r12, %rcx
	subq %rax, %rcx
	cmpq $4, %rcx
	jb phase1_tail_check

	# Compute address for A[i*n + j] = A_row_base + j*8
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r8, %rcx   # rcx = &A[i*n + j]

	# Compute address for y1[j]
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r15, %rdx   # rdx = &y1[j]

	# Load 4 doubles from A and y1
	vmovupd (%rcx), %ymm0
	vmovupd (%rdx), %ymm1

	# Multiply element-wise: ymm2 = ymm0 * ymm1
	vmulpd %ymm1, %ymm0, %ymm2

	# Horizontal sum of ymm2
	# Extract low and high 128-bit halves
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm2
	vaddpd %xmm3, %xmm2, %xmm2
	# Now xmm2 = [a0+a2, a1+a3, ?, ?]
	# Shuffle to get [a1+a3, a0+a2, ?, ?]
	vshufpd $0x1, %xmm2, %xmm2, %xmm3
	vaddpd %xmm3, %xmm2, %xmm2
	# Now xmm2 = [a0+a1+a2+a3, a0+a1+a2+a3, ?, ?]
	# Add to accumulator
	vaddsd %xmm2, %xmm0, %xmm0

	# Advance j by 4
	addq $4, %rax
	jmp phase1_loop_j

phase1_tail_check:
	# Check if there are remaining elements to process
	cmpq %r12, %rax
	je phase1_store_x1

	# Process remaining elements one by one
phase1_tail:
	# Compute address for A[i*n + j] = A_row_base + j*8
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r8, %rcx   # rcx = &A[i*n + j]

	# Compute address for y1[j]
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r15, %rdx   # rdx = &y1[j]

	# Load, multiply, add
	movsd (%rcx), %xmm1
	movsd (%rdx), %xmm2
	vmulsd %xmm2, %xmm1, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	addq $1, %rax
	cmpq %r12, %rax
	jb phase1_tail

phase1_store_x1:
	# Store x1[i]
	movq %r10, %rax
	shlq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	# Next i
	addq $1, %r10
	cmpq %r12, %r10
	jb phase1_loop_i

phase1_done:
	# ===== Phase 2: x2[i] += sum_j A[j*n+i] * y2[j] =====
	# for i = 0 to n-1:
	#   acc = x2[i]
	#   for j = 0 to n-1:
	#     acc += A[j*n+i] * y2[j]
	#   x2[i] = acc

	movq $0, %r10   # r10 = i (outer loop)
phase2_loop_i:
	cmpq %r12, %r10
	je phase2_done

	# Load x2[i] into xmm0
	movq %r10, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	# Inner loop over j (scalar, since A column access is strided)
	movq $0, %rax   # rax = j (inner loop)
phase2_loop_j:
	cmpq %r12, %rax
	je phase2_store_x2

	# Compute address for A[j*n + i]
	movq %rax, %rdx
	imulq %r12, %rdx
	addq %r10, %rdx
	shlq $3, %rdx
	addq %rbx, %rdx   # rdx = &A[j*n + i]

	# Compute address for y2[j]
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r11, %rcx   # rcx = &y2[j]

	# Load, multiply, add
	movsd (%rdx), %xmm1
	movsd (%rcx), %xmm2
	vmulsd %xmm2, %xmm1, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	addq $1, %rax
	cmpq %r12, %rax
	jb phase2_loop_j

phase2_store_x2:
	# Store x2[i]
	movq %r10, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)

	# Next i
	addq $1, %r10
	cmpq %r12, %r10
	jb phase2_loop_i

phase2_done:
	# Restore callee-saved registers and return
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack, "", @progbits
