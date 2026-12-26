	.text
	.globl	syrk
	.p2align	4

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# Save inputs
	movq	%rdi, %r12		# n
	movq	%rsi, %r15		# m
	vmovsd	%xmm0, %xmm5		# alpha
	vmovsd	%xmm1, %xmm6		# beta
	movq	%r8,	%rcx		# C base
	movq	%r9,	%rbx		# A base

	# Precompute vec_count = m / 8
	movq	%r15, %rax
	shrq	$3, %rax		# %rax = vec_count
	movq	%rax, %r9		# %r9 = vec_count

	# Set up pointers for i=0
	movq	%rbx, %r10		# A_i_ptr
	movq	%rcx, %r11		# C_i_ptr (Wait, r11 was A_j_ptr in previous plan. Let's use r11 for C_i_ptr and r14 for A_j_ptr?)
	# Let's use:
	# %r10: A_i_ptr
	# %r11: C_i_ptr
	# %r14: j
	# %r13: i
	# %r9:  vec_count
	# %r15: m
	# %r12: n
	# %rbx: A base
	# %rcx: C base
	# %xmm5: alpha
	# %xmm6: beta
	# %rax, %rdx, %rcx, %rsi, %rdi, %r8, %r14 (volatile?)
	# r8 is callee-saved? No, r8 is caller-saved in SysV? 
	# SysV AMD64:
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
	# Callee-saved: rbx, rbp, r12, r13, r14, r15
	# So r8, r9, r10, r11 are volatile. We can use them freely without saving.
	# But I already pushed r10, r11, r9, r8. That's okay, just extra pushes.
	
	# Let's use r8 for C_i_ptr.
	movq	%rcx, %r8		# C_i_ptr

	movq	$0, %r13		# i = 0

.Li_loop:
	cmpq	%r12, %r13
	jge	.Ldone

	# j loop: j = 0 to i
	movq	%rbx, %r11		# A_j_ptr starts at A
	movq	$0, %r14		# j = 0

.Lj_loop:
	cmpq	%r14, %r13
	jg	.Lnext_i

	# Zero accumulator
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector k-loop: process m/8 chunks
	movq	%r9, %r10		# %r10 = count
	movq	%r10, %rax		# Wait, r10 is count. We need pointers.
	# Let's use %rax for A_i_ptr copy, %rdx for A_j_ptr copy.
	movq	%r10, %rax		# This is wrong. r10 is count.
	
	# Let's use:
	# %r10: count
	# %rax: A_i_ptr
	# %rdx: A_j_ptr
	
	movq	%r10, %rdi		# Temp for count? No.
	# Let's just use %rax and %rdx as pointers, and %r10 as count.
	
	movq	%r10, %r11		# Wait, r11 is A_j_ptr base.
	# Let's save A_j_ptr base in %r11.
	# And use %rdx for A_j_ptr copy.
	
	movq	%r10, %rax		# No.
	
	# Correct setup:
	movq	%r10, %rcx		# %rcx = count (volatile)
	movq	%r10, %r10		# Wait, I'm confusing myself.
	
	# Let's use:
	# %r9: vec_count
	# %rax: A_i_ptr
	# %rdx: A_j_ptr
	# %rcx: count
	
	movq	%r9, %rcx		# %rcx = count
	movq	%r10, %rax		# %rax = A_i_ptr
	movq	%r11, %rdx		# %rdx = A_j_ptr

	cmpq	$0, %rcx
	je	.Lk_vec_done

.Lk_vec_body:
	vmovupd	(%rax), %ymm3
	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	
	addq	$64, %rax
	addq	$64, %rdx
	decq	%rcx
	jnz	.Lk_vec_body

.Lk_vec_done:
	# Tail handling
	movq	%r15, %rax		# m
	andq	$7, %rax		# tail_len
	
	cmpq	$0, %rax
	je	.Lk_done

	vxorps	%xmm7, %xmm7, %xmm7	# tail_sum = 0

.Ltail_loop:
	vmovsd	(%rdx), %xmm3
	vmovsd	(%rax, %rdx), %xmm4	# Wrong. rax is count.
	# We need to use the pointers %rax (A_i_ptr) and %rdx (A_j_ptr) which were advanced in vector loop.
	# But we overwrote %rax with tail_len.
	# So we lost the pointers.
	# We must save the pointers or recompute them.
	# Let's recompute the pointers for the tail.
	# Tail start offset = (m / 8) * 8 = m - (m % 8).
	# A_i_tail = A_base + i * m * 8 + (m - tail_len) * 8
	# This is complex.
	
	# Let's save the pointers before overwriting %rax.
	# Move %rax (A_i_ptr) to %rsi?
	# Move %rdx (A_j_ptr) to %rsi?
	
	# Let's use %rsi and %rsi? No.
	# Let's use %r8 and %r10?
	# r8 is C_i_ptr. r10 was count.
	
	# Let's save %rax to %rsi and %rdx to %r10.
	# But we need to do this before computing tail_len.
	
	# Backtrack:
	# After .Lk_vec_body, %rax and %rdx hold the advanced pointers.
	# Save them:
	movq	%rax, %rsi		# %rsi = A_i_ptr (tail start)
	movq	%rdx, %r10		# %r10 = A_j_ptr (tail start)
	
	# Now compute tail_len in %rax.
	movq	%r15, %rax		# m
	andq	$7, %rax		# tail_len

.Ltail_loop_fixed:
	vmovsd	(%rsi), %xmm3
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7
	
	addq	$8, %rsi
	addq	$8, %r10
	decq	%rax
	jnz	.Ltail_loop_fixed

.Lk_done:
	# Reduce %ymm0 to scalar in %xmm0
	vextractf128	$1, %ymm0, %xmm1	# High 4: [s4, s5, s6, s7]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [s0+s4, s1+s5, s2+s6, s3+s7]
	
	# Reduce %xmm0: [a, b, c, d] -> a+b+c+d
	vshufpd	$0x1, %xmm0, %xmm1	# %xmm1 = [b, a, d, c]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [a+b, a+b, c+d, c+d]
	
	# Add lane 0 and lane 2
	movhlps	%xmm0, %xmm1	# %xmm1 = [c+d, c+d, 0, 0]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [a+b+c+d, a+b+c+d, c+d, c+d]
	
	# Add tail sum
	vaddsd	%xmm7, %xmm0, %xmm0	# %xmm0 = total dot product

	# Compute C[i][j] = alpha * dot + beta * C[i][j]
	# Load C[i][j]
	# Address: C_i_ptr + j * 8
	# C_i_ptr is in %r8. j is in %r14.
	vmovsd	(%r8, %r14, 8), %xmm4
	
	# alpha * dot
	vmulsd	%xmm0, %xmm5, %xmm3	# %xmm3 = alpha * dot
	
	# beta * C
	vmulsd	%xmm4, %xmm6, %xmm1	# %xmm1 = beta * C
	
	# Add
	vaddsd	%xmm1, %xmm3, %xmm3	# %xmm3 = alpha*dot + beta*C
	
	# Store
	vmovsd	%xmm3, (%r8, %r14, 8)

	# Update A_j_ptr
	# A_j_ptr += A_stride
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11
	
	incq	%r14
	jmp	.Lj_loop

.Lnext_i:
	incq	%r13
	cmpq	%r12, %r13
	jge	.Ldone

	# Update A_i_ptr and C_i_ptr
	# A_i_ptr += A_stride
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10
	
	# C_i_ptr += C_stride
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	
	# Reset A_j_ptr to A
	movq	%rbx, %r11

	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
