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

	# Save arguments into callee-saved or dedicated registers
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = x1
	movq %rdx, %r14   # r14 = x2
	movq %rcx, %r15   # r15 = y_1
	movq %r8, %rax    # rax = y_2 (temporary, we'll use it carefully)
	movq %r9, %rbx    # rbx = A

	# Let's reassign to be clearer:
	# We need: n, x1, x2, y1, y2, A
	# Let's use:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# rbx = A
	# r11 = y2 (volatile, but we can use it or save another way)
	# Actually, let's save y2 in a callee-saved? No, we already saved all.
	# Let's use:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# rbx = A
	# r11 = y2

	movq %rax, %r11   # r11 = y2

	# ===== Phase 1: x1[i] += sum_j A[i*n+j] * y1[j] =====
	# Outer loop over i
	movq $0, %r12  # Wait, r12 is n. Let's use a different counter.
	# Let me reassign:
	# r12 = n (original)
	# Let's use r10 as outer loop index i (volatile)
	# r11 = y2
	# Let me reorganize:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# rbx = A
	# r11 = y2

	# Phase 1
	movq $0, %r10   # r10 = i (outer loop index for Phase 1)
phase1_outer:
	cmpq %r12, %r10
	je phase2_start

	# Load x1[i] into xmm0 as accumulator
	movq %r13, %rax
	movq %r10, %rdx
	shlq $3, %rdx
	addq %rax, %rdx
	movsd (%rdx), %xmm0   # xmm0 = x1[i]

	# Set up inner loop over j
	movq $0, %r10  # Wait, r10 was i. Let me use r11? No, r11=y2.
	# Let me use rax for j (volatile)
	movq $0, %rax   # rax = j (inner loop index for Phase 1)
phase1_inner:
	cmpq %r12, %rax
	je phase1_tail

	# Process 4 elements at a time with AVX2
	# Compute address for A[i*n + j]
	movq %r12, %rdx
	movq %r15, %rcx   # rcx = y1 base (but r15=y1, let me re-check)
	# Wait, I set r15=y1. Let me use consistent names:
	# r13 = x1, r15 = y1, rbx = A

	# Address for A[i*n + j]: A_base + (i*n + j)*8
	# i is in... I need i. Let me save i elsewhere.
	# Let me restructure: use r10 for i, rax for j, and we need i for address calc.
	# Let me save i in r10 and j in rax.

	# Actually, let me restart register allocation more carefully.
	# Callee-saved available after saving: rbx, r12, r13, r14, r15
	# Let me assign:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# rbx = A
	# For y2, I'll use a volatile register, say r11
	# For loop indices: r10 for outer i, rax for inner j

	# I already have:
	# r12 = n, r13 = x1, r14 = x2, r15 = y1, rbx = A, r11 = y2

	# Let me redo Phase 1 with clear register usage:
	# r10 = i (outer)
	# rax = j (inner)
	# xmm0 = accumulator for x1[i]

	# For each i:
	#   xmm0 = x1[i]
	#   for j in 0..n-1:
	#     process 4 at a time
	#   x1[i] = xmm0

	# Let me restart Phase 1 properly.
	# First, let me fix the outer loop. I had r10=i but then overwrote rax.

	# Let me scrap and redo more carefully.

	# I'll use:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y1
	# rbx = A
	# r11 = y2
	# r10 = i (outer loop)
	# rax = j (inner loop)
	# xmm0 = scalar accumulator

	# Phase 1:
	# for i = 0 to n-1:
	#   xmm0 = x1[i]
	#   for j = 0 to n-1:
	#     (process 4 at a time)
	#   x1[i] = xmm0

	movq $0, %r10
phase1_loop_i:
	cmpq %r12, %r10
	je phase1_done

	# xmm0 = x1[i]
	movq %r10, %rdx
	shlq $3, %rdx
	addq %r13, %rdx
	movsd (%rdx), %xmm0

	# Inner loop over j, processing 4 at a time
	movq $0, %rax
phase1_loop_j:
	cmpq %r12, %rax
	je phase1_loop_i_tail_check

	# Check if we can do 4 more
	movq %r12, %rdx
	subq %rax, %rdx
	cmpl $4, %edx
	jl phase1_loop_j_tail

	# Address for A[i*n + j]: rbx + (i*n + j)*8
	movq %r10, %rdx
	imulq %r12, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	addq %rbx, %rdx   # rdx = &A[i*n + j]

	# Address for y1[j]: r15 + j*8
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r15, %rcx   # rcx = &y1[j]

	# Load 4 doubles from A and y1
	vmovupd (%rdx), %ymm0
	vmovupd (%rcx), %ymm1

	# Multiply: ymm2 = ymm0 * ymm1
	vmulpd %ymm1, %ymm0, %ymm2

	# Horizontal sum of ymm2 into a scalar
	# Extract low 128 bits
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm2
	vaddpd %xmm3, %xmm2, %xmm2
	# Now xmm2 has [sum0, sum1, ?, ?] where sum0 = a0+a2? No.
	# ymm2 = [a0, a1, a2, a3]
	# low 128: [a0, a1], high 128: [a2, a3]
	# add: [a0+a2, a1+a3, ?, ?]
	# We want the sum of all 4.
	# Use shufpd to get [a0+a2, a1+a3, a0+a2, a1+a3] then add?
	# Or: shufpd to swap, add, then extract.
	vshufpd $0x1, %xmm2, %xmm2, %xmm3
	vaddpd %xmm3, %xmm2, %xmm2
	# Now xmm2 = [a0+a1+a2+a3, a0+a1+a2+a3, ?, ?]
	# Add to xmm0
	vaddsd %xmm2, %xmm0, %xmm0

	# Advance j by 4
	addq $4, %rax
	jmp phase1_loop_j

phase1_loop_j_tail:
	# Process remaining j (0 to 3 elements)
	movq %r12, %rdx
	subq %rax, %rdx
	cmpq $0, %rdx
	je phase1_store_x1

	# Scalar tail
phase1_tail_scalar:
	# Address for A[i*n + j]
	movq %r10, %rdx
	imulq %r12, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	addq %rbx, %rdx

	# Address for y1[j]
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r15, %rcx

	movsd (%rdx), %xmm1
	movsd (%rcx), %xmm2
	vmulsd %xmm2, %xmm1, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	addq $1, %rax
	cmpq %r12, %rax
	jl phase1_tail_scalar

phase1_store_x1:
	# Store xmm0 back to x1[i]
	movq %r10, %rdx
	shlq $3, %rdx
	addq %r13, %rdx
	movsd %xmm0, (%rdx)

	# Next i
phase1_loop_i_tail_check:
	addq $1, %r10
	cmpq %r12, %r10
	jl phase1_loop_i

phase1_done:
phase2_start:
	# ===== Phase 2: x2[i] += sum_j A[j*n+i] * y2[j] =====
	# Scalar inner loop
	movq $0, %r10   # r10 = i
phase2_loop_i:
	cmpq %r12, %r10
	je phase2_done

	# xmm0 = x2[i]
	movq %r10, %rdx
	shlq $3, %rdx
	addq %r14, %rdx
	movsd (%rdx), %xmm0

	# Inner loop over j
	movq $0, %rax   # rax = j
phase2_loop_j:
	cmpq %r12, %rax
	je phase2_store_x2

	# Address for A[j*n + i]: rbx + (j*n + i)*8
	movq %rax, %rdx
	imulq %r12, %rdx
	addq %r10, %rdx
	shlq $3, %rdx
	addq %rbx, %rdx

	# Address for y2[j]: r11 + j*8
	movq %rax, %rcx
	shlq $3, %rcx
	addq %r11, %rcx

	movsd (%rdx), %xmm1
	movsd (%rcx), %xmm2
	vmulsd %xmm2, %xmm1, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	addq $1, %rax
	jmp phase2_loop_j

phase2_store_x2:
	# Store xmm0 back to x2[i]
	movq %r10, %rdx
	shlq $3, %rdx
	addq %r14, %rdx
	movsd %xmm0, (%rdx)

	addq $1, %r10
	cmpq %r12, %r10
	jl phase2_loop_i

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
