	.text
	.globl gemm
	.type gemm, @function
gemm:
	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk
	# xmm0 = alpha, xmm1 = beta
	# rcx = C, r8 = A, r9 = B

	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Move base pointers to callee-saved registers
	movq %rcx, %r13      # r13 = C
	movq %r8, %r14       # r14 = A (base)
	movq %r9, %r15       # r15 = B (base)

	# Precompute alpha * B elements or handle in loop. 
	# We'll hoist alpha broadcast.
	vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (4 lanes)

	xorq %r10, %r10             # r10 = i
i_loop:
	cmpq %rdi, %r10
	jge .done

	# Compute row offsets
	movq %r10, %rax
	imulq %rsi, %rax
	leaq (%r13, %rax, 8), %rbp  # rbp = &C[i][0]
	
	movq %r10, %rax
	imulq %rdx, %rax
	leaq (%r14, %rax, 8), %rbx  # rbx = &A[i][0]

	# --- Phase 1: Scale C row by beta ---
	vbroadcastsd %xmm1, %ymm2   # ymm2 = beta
	xorq %r11, %r11             # r11 = j
scale_loop:
	lea (%r11), %rax
	addq $8, %r11               # increment j for next iteration check
	
	# Process 8 doubles per iteration (2 ymm)
	# Actually, let's process 4 doubles (1 ymm) to keep simple, or 8 for Unrolled.
	# Let's do 4 (one ymm).
	# j is the offset in elements for the current row.
	
	# We need to loop until j >= nj
	# Current j is in %r11 (offset 0..nj)
	
	cmpq %rsi, %rax
	jge end_scale
	
	# Vector part (up to 4)
	# This requires bounds checking for the tail (since nj is arbitrary).
	
	# Optimization: Check if at least 4 elements remain
	movq %rsi, %rcx
	subq %rax, %rcx
	cmpq $4, %rcx
	jl scale_tail
	
	# Vector Body
	vmovupd (%rbp, %rax, 8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rbp, %rax, 8)
	
	addq $4, %rax
	# Adjust r11 which was manually incremented by 8 earlier? No, let's use standard index.
	
	# Refactor Loop Structure:
	# Outer: i
	#   Scale Loop: k = 0..nj-1 (packed into vector)
	#   Mul-Add Loop: k_loop, j_loop (packed into vector)

	# Let's restart the logic in the final block. The draft above is getting confusing with indices.
	# I will generate the clean code now.
