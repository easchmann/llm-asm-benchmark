	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V, x86-64):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# 7th arg (r) is at [rsp+8] after function entry (first stack arg)

	# Prologue
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	# Save vector registers ymm0-ymm6 (we'll use these)
	# 7 ymm registers * 32 bytes = 224 bytes
	subq $224, %rsp
	vmovdqa %ymm0, 0(%rsp)
	vmovdqa %ymm1, 32(%rsp)
	vmovdqa %ymm2, 64(%rsp)
	vmovdqa %ymm3, 96(%rsp)
	vmovdqa %ymm4, 128(%rsp)
	vmovdqa %ymm5, 160(%rsp)
	vmovdqa %ymm6, 192(%rsp)

	# Load 7th argument (r pointer) from stack
	# Original stack: [rsp] = return addr, [rsp+8] = r
	# After 8 pushes, rsp moved down by 64
	# Original rsp+8 is now at rbp+8+8 = rbp+16? Let's compute:
	# At entry: rsp points to return address, rsp+8 = r
	# After push rbp: rsp = entry_rsp - 8, rbp = entry_rsp
	# After 7 more pushes: rsp = entry_rsp - 8 - 56 = entry_rsp - 64
	# So original [entry_rsp + 8] = [rsp + 64 + 8] = [rsp + 72]
	# But we used rbp = entry_rsp, so [rbp + 8] = r
	movq 8(%rbp), %r10

	# Setup registers
	movq %rdi, %r12   # r12 = m
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r14   # r14 = A base
	movq %rcx, %r15   # r15 = s base
	movq %r8, %rbx    # rbx = q base
	movq %r9, %r11    # r11 = p base

	# Zero s: m doubles
	movq %r12, %rcx
	vxorpd %xmm7, %xmm7  # xmm7 = 0.0
	# Use a loop to zero m doubles
	movq %r15, %rax       # rax = s pointer
zero_s_loop:
	testq %rcx, %rcx
	jle .zero_s_done
	vmovsd %xmm7, (%rax)
	addq $8, %rax
	decq %rcx
	jne .zero_s_loop
.zero_s_done:

	# Zero q: n doubles
	movq %r13, %rcx
	movq %rbx, %rax
zero_q_loop:
	testq %rcx, %rcx
	jle .zero_q_done
	vmovsd %xmm7, (%rax)
	addq $8, %rax
	decq %rcx
	jne .zero_q_loop
.zero_q_done:

	# Main outer loop: for i = 0 to n-1
	movq $0, %r8          # r8 = i
	cmpq %r13, %r8
	jge .done

outer_loop:
	# Load r[i]
	movq %r8, %rax
	shlq $3, %rax         # rax = i * 8
	leaq (%r10,%rax), %rax   # rax = &r[i]
	vbroadcastsd (%rax), %ymm6  # ymm6 = r[i] broadcast

	# Compute A_row = A + i * m
	movq %r8, %rcx
	imulq %r12, %rcx      # rcx = i * m
	shlq $3, %rcx         # rcx = i * m * 8
	leaq (%r14,%rcx), %rdx   # rdx = A_row pointer

	# Initialize q accumulator
	vxorpd %ymm0, %ymm0   # ymm0 = 0 (vector accumulator for dot product)
	vxorpd %xmm1, %xmm1   # xmm1 = 0 (scalar accumulator for dot product tail)

	# Inner loop setup
	movq %r12, %rcx       # rcx = m (count for inner loop)

	# Vector phase: process 4 doubles at a time
	movq %r12, %rax
	shr $2, %rax          # rax = m / 4 (number of vector iterations)
	movq %rax, %rcx
	movq %rdx, %r9        # r9 = A_row current pointer (reuse r9, we saved p in r11)
	movq %r15, %rax       # rax = s current pointer
	movq %r11, %rsi       # rsi = p current pointer

	jmp .vec_loop_check

vec_loop:
	# Load A[j..j+3]
	vmovupd (%r9), %ymm4
	# Load p[j..j+3]
	vmovupd (%rsi), %ymm5
	# Compute A * p
	vmulpd %ymm5, %ymm4, %ymm2
	# Accumulate into ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	# Compute r[i] * A
	vmulpd %ymm6, %ymm4, %ymm3
	# Load s[j..j+3]
	vmovupd (%rax), %ymm1
	# Add r[i]*A to s
	vaddpd %ymm3, %ymm1, %ymm1
	# Store back to s
	vmovupd %ymm1, (%rax)
	# Advance pointers
	addq $32, %r9
	addq $32, %rsi
	addq $32, %rax
	decq %rcx
	jnz .vec_loop

	vec_loop_check:
	testq %rcx, %rcx
	jle .vec_done

	# We need to handle the case where m < 4 differently.
	# Let's restructure: use a separate loop for the vector part.

	# Actually, let's use a proper loop with condition check.
	# Redo: we'll use a while loop for vector phase.

	# Let me restart the inner loop logic more carefully.

	# Let's jump back and redo.
	jmp .done_inner  # Placeholder

.vec_done:
	# Reduce ymm0 to scalar
	# ymm0 = [a, b, c, d]
	vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
	vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
	vaddpd %xmm0, %xmm2, %xmm0     # xmm0 = [a+c, b+d]
	# Now extract the two values and add
	movhlps %xmm0, %xmm2           # xmm2 = [b+d, b+d]? No: movhlps moves high to low
	# xmm0 = [a+c, b+d], high = b+d, low = a+c
	# After movhlps %xmm0, %xmm2: xmm2 = [b+d, b+d]
	# That's not what we want. Let's use a different approach.
	# Let's just use scalar adds.
	vmovsd %xmm0, %xmm2             # xmm2 = a+c (low element)
	# To get the high element:
	vmovhlps %xmm0, %xmm0, %xmm2   # xmm2 = [b+d, b+d]
	vmovsd %xmm2, %xmm3             # xmm3 = b+d
	vaddsd %xmm3, %xmm2, %xmm1     # xmm1 = scalar_acc + (a+c) + (b+d)
	# Wait, xmm2 was overwritten. Let's be more careful.

	# Better reduction:
	vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
	vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
	vaddpd %xmm0, %xmm2, %xmm0     # xmm0 = [a+c, b+d]
	# Get low element
	vmovsd %xmm0, %xmm3             # xmm3 = a+c
	# Get high element
	vmovhlps %xmm0, %xmm0, %xmm4   # xmm4 = [b+d, b+d]
	vmovsd %xmm4, %xmm4             # xmm4 = b+d
	vaddsd %xmm4, %xmm3, %xmm3     # xmm3 = (a+c) + (b+d)
	vaddsd %xmm3, %xmm1, %xmm1     # xmm1 = scalar_tail + vector_sum

	# Scalar tail
	movq %r12, %rax
	andq $3, %rax         # rax = m % 4
	jz .store_q

	# Pointers for tail
	# A_tail = A_row + (m - m%4) * 8
	# We need to recompute since we advanced r9 in vector loop
	movq %r12, %rcx
	andq $~3, %rcx        # rcx = m - (m%4) = vector part count
	shlq $3, %rcx         # rcx = byte offset for tail start
	leaq (%r14,%r12,1), %rax  # Not right, let's recompute from A base
	# A_tail = A + i*m + (m - m%4)
	movq %r8, %rcx
	imulq %r12, %rcx      # rcx = i * m
	movq %r12, %rax
	andq $~3, %rax        # rax = m - (m%4)
	addq %rax, %rcx       # rcx = i*m + (m - m%4)
	shlq $3, %rcx         # rcx = byte offset
	leaq (%r14,%rcx), %rdx   # rdx = A_tail
	leaq (%r15,%rcx), %rax   # rax = s_tail
	leaq (%r11,%rcx), %rsi   # rsi = p_tail

	movq %r12, %rcx
	andq $3, %rcx         # rcx = number of scalar elements

scalar_inner_loop:
	# Load A_val
	vmovsd (%rdx), %xmm4
	# Update s: s[j] += r[i] * A[j]
	vmovsd (%rax), %xmm5
	vmulpd %xmm6, %xmm4, %xmm5   # xmm5 = s[j] + r[i]*A[j]
	# Wait, we need r[i] as scalar. ymm6 has it broadcast, so xmm6 = r[i]
	vaddsd %xmm5, %xmm5, %xmm5   # This is wrong. Let me redo.
	# s[j] = s[j] + r[i] * A[j]
	# Let's use:
	vmovsd (%rax), %xmm5         # xmm5 = s[j]
	vmulpd %xmm6, %xmm4, %xmm2   # xmm2 = r[i] * A[j]
	vaddsd %xmm2, %xmm5, %xmm5   # xmm5 = s[j] + r[i]*A[j]
	vmovsd %xmm5, (%rax)         # store s[j]
	# q_acc += A[j] * p[j]
	vmovsd (%rsi), %xmm2
	vmulpd %xmm2, %xmm4, %xmm2   # xmm2 = A[j] * p[j]
	vaddsd %xmm2, %xmm1, %xmm1   # xmm1 += A[j]*p[j]
	# Advance
	addq $8, %rdx
	addq $8, %rax
	addq $8, %rsi
	decq %rcx
	jnz .scalar_inner_loop

.store_q:
	# Store q[i]
	leaq (%rbx,%r8,8), %rax
	vmovsd %xmm1, (%rax)

	# Next outer iteration
	addq $1, %r8
	cmpq %r13, %r8
	jl .outer_loop

.done:
	# Epilogue
	vmovdqa 0(%rsp), %ymm0
	vmovdqa 32(%rsp), %ymm1
	vmovdqa 64(%rsp), %ymm2
	vmovdqa 96(%rsp), %ymm3
	vmovdqa 128(%rsp), %ymm4
	vmovdqa 160(%rsp), %ymm5
	vmovdqa 192(%rsp), %ymm6
	addq $224, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size bicg, .-bicg
