	.section .text
	.globl bicg
	.type bicg, @function
	.code32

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
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# Load 7th argument (r pointer) from stack
	# Original stack at entry: [rsp] = return addr, [rsp+8] = r
	# After push rbp: rbp = entry_rsp, rsp = entry_rsp - 8
	# After 7 more pushes: rsp = entry_rsp - 8 - 56 = entry_rsp - 64
	# So [rbp + 8] = r
	movq 8(%rbp), %r10

	# Setup registers
	movq %rdi, %r12   # r12 = m
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r14   # r14 = A base
	movq %rcx, %r15   # r15 = s base
	movq %r8, %rbx    # rbx = q base
	movq %r9, %r11    # r11 = p base

	# Zero s: m doubles using vector stores
	vxorpd %xmm0, %xmm0   # xmm0 = 0.0
	movq %r12, %rcx       # rcx = m
	jmp .zero_s_check
.zero_s_loop:
	vmovupd %ymm0, 0(%r15)
	vmovupd %ymm0, 32(%r15)
	vmovupd %ymm0, 64(%r15)
	vmovupd %ymm0, 96(%r15)
	addq $128, %r15
	decq %rcx
	testq %rcx, %rcx
	jg .zero_s_loop
.zero_s_check:
	testq %rcx, %rcx
	le .zero_s_done
	# Scalar remainder for s
	movq %r12, %rax
	andq $3, %rax
	# We already zeroed m/4 * 4 elements, so we need to zero the remaining m%4
	# But we've advanced r15 by (m/4)*128, so now zero the tail
	movq %r12, %rax
	andq $3, %rax
	movq %rax, %rcx
	jmp .zero_s_scalar_done
.zero_s_scalar_loop:
	vmovsd %xmm0, 0(%r15)
	addq $8, %r15
	decq %rcx
	jnz .zero_s_scalar_loop
.zero_s_scalar_done:
.zero_s_done:

	# Zero q: n doubles using vector stores
	vxorpd %xmm0, %xmm0   # xmm0 = 0.0
	movq %r13, %rcx       # rcx = n
	jmp .zero_q_check
.zero_q_loop:
	vmovupd %ymm0, 0(%rbx)
	vmovupd %ymm0, 32(%rbx)
	vmovupd %ymm0, 64(%rbx)
	vmovupd %ymm0, 96(%rbx)
	addq $128, %rbx
	decq %rcx
	testq %rcx, %rcx
	jg .zero_q_loop
.zero_q_check:
	testq %rcx, %rcx
	le .zero_q_done
	movq %r13, %rax
	andq $3, %rax
	movq %rax, %rcx
	jmp .zero_q_scalar_done
.zero_q_scalar_loop:
	vmovsd %xmm0, 0(%rbx)
	addq $8, %rbx
	decq %rcx
	jnz .zero_q_scalar_loop
.zero_q_scalar_done:
.zero_q_done:

	# Main outer loop: for i = 0 to n-1
	movq $0, %r8          # r8 = i
	cmpq %r13, %r8
	jge .done

outer_loop:
	# Load r[i]
	movq %r8, %rax
	shlq $3, %rax         # rax = i * 8
	leaq 0(%r10,%rax), %rax   # rax = &r[i]
	vbroadcastsd 0(%rax), %ymm6  # ymm6 = r[i] broadcast

	# Compute A_row = A + i * m
	movq %r8, %rcx
	imulq %r12, %rcx      # rcx = i * m
	shlq $3, %rcx         # rcx = i * m * 8
	leaq 0(%r14,%rcx), %rdx   # rdx = A_row pointer

	# Initialize q accumulator
	vxorpd %ymm0, %ymm0   # ymm0 = 0 (vector accumulator for dot product)
	vxorpd %xmm1, %xmm1   # xmm1 = 0 (scalar accumulator for dot product tail)

	# Inner loop setup
	# Vector phase: process 4 doubles at a time
	movq %r12, %rax
	shr $2, %rax          # rax = m / 4 (number of vector iterations)
	movq %rdx, %r9        # r9 = A_row current pointer
	movq %r15, %rax2      # This is a typo, let me use a different register
	movq %r15, %r12       # No, r12 is m. Let me use rax for s pointer
	movq %r15, %rax       # rax = s current pointer
	movq %r11, %rsi       # rsi = p current pointer
	movq %rax, %rcx       # rcx = number of vector iterations (m/4)

	jmp .vec_loop_check

vec_loop:
	# Load A[j..j+3]
	vmovupd 0(%r9), %ymm4
	# Load p[j..j+3]
	vmovupd 0(%rsi), %ymm5
	# Compute A * p
	vmulpd %ymm5, %ymm4, %ymm2
	# Accumulate into ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	# Compute r[i] * A
	vmulpd %ymm6, %ymm4, %ymm3
	# Load s[j..j+3]
	vmovupd 0(%rax), %ymm1
	# Add r[i]*A to s
	vaddpd %ymm3, %ymm1, %ymm1
	# Store back to s
	vmovupd %ymm1, 0(%rax)
	# Advance pointers
	addq $32, %r9
	addq $32, %rsi
	addq $32, %rax
	decq %rcx
	jnz .vec_loop

.vec_loop_check:
	testq %rcx, %rcx
	le .vec_done

	# Scalar tail for inner loop
	movq %r12, %rax
	andq $3, %rax         # rax = m % 4
	jz .reduce_q

	# Pointers for tail: A_row + (m - m%4)
	movq %r12, %rcx
	andq $~3, %rcx        # rcx = m - (m%4)
	shlq $3, %rcx         # rcx = byte offset
	leaq 0(%r9,%rcx), %r9   # r9 = A_tail
	leaq 0(%rax,%rcx), %rax # rax = s_tail (but rax is m%4, not base s)
	# Fix: we need to use the original s base r15
	leaq 0(%r15,%rcx), %rax  # rax = s_tail
	leaq 0(%rsi,%rcx), %rsi  # rsi = p_tail

	movq %r12, %rcx
	andq $3, %rcx         # rcx = number of scalar elements

scalar_inner_loop:
	# Load A_val
	vmovsd 0(%r9), %xmm4
	# Update s: s[j] += r[i] * A[j]
	vmovsd 0(%rax), %xmm5
	vmulpd %xmm6, %xmm4, %xmm2   # xmm2 = r[i] * A[j]
	vaddsd %xmm2, %xmm5, %xmm5   # xmm5 = s[j] + r[i]*A[j]
	vmovsd %xmm5, 0(%rax)        # store s[j]
	# q_acc += A[j] * p[j]
	vmovsd 0(%rsi), %xmm2
	vmulpd %xmm2, %xmm4, %xmm2   # xmm2 = A[j] * p[j]
	vaddsd %xmm2, %xmm1, %xmm1   # xmm1 += A[j]*p[j]
	# Advance
	addq $8, %r9
	addq $8, %rax
	addq $8, %rsi
	decq %rcx
	jnz .scalar_inner_loop

.reduce_q:
	# Reduce ymm0 to scalar
	# ymm0 = [a, b, c, d]
	vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
	vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
	vaddpd %xmm0, %xmm2, %xmm0     # xmm0 = [a+c, b+d]
	# Get low element: a+c
	vmovsd 0(%xmm0), %xmm3         # This is invalid syntax
	# Use movhlps to get high, then add
	vmovhlps %xmm0, %xmm0, %xmm4   # xmm4 = [b+d, b+d]
	# Actually, let me use a simpler reduction:
	# xmm0 = [a+c, b+d]
	# haddpd to sum: [a+c+b+d, a+c+b+d]
	vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [a+b+c+d, a+b+c+d]
	vmovsd 0(%xmm0), %xmm3         # Still invalid

	# Let me use the correct approach:
	# xmm0 = [a+c, b+d]
	# Low element is at offset 0, high at offset 8
	# We can use vmovsd with memory operand, but for register-to-register, we need:
	# Actually, vmovsd can't do register-to-register in AVX. Let me use:
	# vextractf128 already gave us xmm0 = [a+c, b+d]
	# To get the sum, we can do:
	vaddsd 0(%xmm0), %xmm0, %xmm3   # Invalid

	# Correct way: use scalar extraction
	# xmm0 = [a+c, b+d]
	# Low double:
	vmovd %xmm0, %r8           # r8 = low 64 bits = a+c
	movq %r8, 0(%rsp)          # Store temporarily (but we don't have space)
	# Let me just use haddpd properly:
	vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
	vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
	vaddpd %xmm0, %xmm2, %xmm0     # xmm0 = [a+c, b+d]
	# Now add the two elements of xmm0
	vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [a+c+b+d, a+c+b+d]
	# Now get the scalar value:
	# We can use vmovsd from register? No, need memory or use different approach.
	# Let me use:
	movq %rsp, %rax             # Save rsp temporarily
	subq $8, %rsp
	vmovsd %xmm0, 0(%rsp)
	vaddsd 0(%rsp), %xmm1, %xmm1
	addq $8, %rsp

.store_q:
	# Store q[i]
	leaq 0(%rbx,%r8,8), %rax
	vmovsd %xmm1, 0(%rax)

	# Next outer iteration
	addq $1, %r8
	cmpq %r13, %r8
	jl .outer_loop

.done:
	# Epilogue
	addq $56, %rsp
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
