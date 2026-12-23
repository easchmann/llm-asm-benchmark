	.text
	.globl	syrk
	.p2align	4

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi = n, rsi = m, rdx = alpha (in xmm0), rcx = beta (in xmm1), r8 = C, r9 = A

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save inputs
	movq	%rdi, %r12	# n
	movq	%rsi, %r15	# m
	vmovsd	%xmm0, %xmm5	# alpha
	vmovsd	%xmm1, %xmm6	# beta
	movq	%r8,	%rcx		# C base
	movq	%r9,	%rbx		# A base

	# Compute strides
	movq	%r15, %rax
	shlq	$3, %rax		# A_stride = m * 8
	movq	%r12, %rdx
	shlq	$3, %rdx		# C_stride = n * 8

	# Set up pointers for i=0
	movq	%rbx, %r11		# A_i_ptr
	movq	%rcx, %r8		# C_i_ptr
	movq	$0, %r13		# i = 0

	# Precompute vec_count = m / 8
	movq	%r15, %rax
	shrq	$3, %rax		# %rax = vec_count

.Li_loop:
	cmpq	%r12, %r13
	jge	.Ldone

	# j loop: j = 0 to i
	movq	%rbx, %r10		# A_j_ptr starts at A
	movq	$0, %r14		# j = 0

.Lj_loop:
	cmpq	%r14, %r13
	jg	.Lnext_i

	# Zero accumulator
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector k-loop: process m/8 chunks
	movq	%rax, %r9		# %r9 = vec_count

.Lk_vec_loop:
	cmpq	$0, %r9
	je	.Lk_vec_done

	# Load A_i[k:k+8] and A_j[k:k+8]
	# Address A_i: r11 + rax*8. We use rax as byte offset.
	# But we need rax to be 0, then 64, 128...
	# Let's use a separate register for offset.
	# We have r9 for count. Let's use rax for offset.
	# Initialize rax to 0 at start of j-loop? No, it changes.
	# Let's just compute address directly.
	# We need to advance rax by 64 each iteration.
	# But rax is currently vec_count. We destroyed it.
	# Let's save vec_count in r15? No, r15 is m.
	# Let's save vec_count in r10? No, r10 is A_j_ptr.
	# Let's save vec_count in r9, and use a different reg for offset.
	# We don't have many registers.
	# Let's restart the k-loop logic with correct register usage.
	# r9 = vec_count
	# We need an offset. Let's use %rax for offset.
	# We must save r9 before overwriting rax? No.
	# Let's just loop rax from 0 to vec_count*64 step 64?
	# vec_count * 64 = m * 8 - (m%8)*8.
	# Let's calculate total_bytes_vec = (m / 8) * 64.
	
	# Let's simplify: use %rax as the loop counter (count down from vec_count).
	# And use %r10 (A_j_ptr) and %r11 (A_i_ptr) with an index?
	# No, base + index is hard if index is not in a register we can use for addressing.
	# Let's just update pointers.
	# Save original A_i_ptr and A_j_ptr?
	# We can just restore them after the loop.
	
	# Let's restart the k-loop properly.
	# Save A_i_ptr and A_j_ptr in stack or regs we don't need?
	# We have r8 (C_i_ptr), r13 (i), r14 (j), r15 (m), r12 (n).
	# We can use rax and rcx as temp pointers? No, rcx is C base.
	# Let's just copy r11 and r10 to rax and rcx?
	# rcx is C base. We can use rdx? rdx is volatile.
	# Let's use rax for A_i_ptr copy and rdx for A_j_ptr copy.
	
	# Correction: The previous plan was messy. Let's do this:
	# Use %rax as the offset in bytes for the vector loop.
	# Initialize %rax = 0.
	# Loop %r9 times (count down).
	
	movq	$0, %rax		# offset
	movq	%rax, %r9		# Wait, we need count.
	
	# Let's just use %rax as the loop counter for vec_count.
	# And compute address as A_i_ptr + rax*64? No, rax is count.
	# Address = A_i_ptr + count * 64.
	# This requires a multiply or shift in the addressing mode.
	# We can do: vmovupd (%r11, %rax, 8), %ymm3  -> No, scale is 8.
	# We want step 64. Scale 8, index = count * 8.
	# So if rax is count, we need index = rax * 8.
	# We can't easily multiply in addressing.
	# Let's just use a pointer that increments by 64.
	
	# Let's use %r10 and %r11 as the moving pointers for the k-loop.
	# Save the base of A_j_ptr (r10_base) and A_i_ptr (r11_base) somewhere.
	# We can save them in %r14? No, r14 is j.
	# We can save them in the stack? Or just recompute.
	# Recomputing is cheap.
	# Let's just save r10 and r11 in %r14 and %r15? No.
	
	# Okay, here is the cleanest way:
	# Use %rax as the byte offset.
	# Loop while rax < (vec_count * 64).
	# But we need to compare.
	# Let's just loop %r9 times, and use %rax as a pointer that starts at 0 and adds 64.
	# But %rax is used for the address offset.
	# So:
	#   movq $0, %rax
	#   movq %r9, %rdx   # save count in rdx?
	#   loop:
	#     vmovupd (%r11, %rax), %ymm3
	#     vmovupd (%r10, %rax), %ymm4
	#     ...
	#     addq $64, %rax
	#     decq %rdx
	#     jnz loop
	
	# Let's implement this.
	
.Lk_vec_loop_start:
	movq	$0, %rax		# byte offset
	movq	%rax, %rdx		# save count in rdx? No, rax is 0.
	movq	%r9, %rdx		# rdx = count
	
	cmpq	$0, %rdx
	je	.Lk_vec_done

.Lk_vec_body:
	vmovupd	(%r11, %rax), %ymm3
	vmovupd	(%r10, %rax), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	
	addq	$64, %rax
	decq	%rdx
	jnz	.Lk_vec_body

.Lk_vec_done:
	# rax now holds the byte offset where the vector loop stopped.
	# This is (m / 8) * 64.
	# Tail elements start at this offset.
	
	# Tail handling
	# Remaining elements = m - (rax / 8)
	movq	%r15, %rdx		# m
	shrq	$3, %rax		# rax = elements processed
	subq	%rax, %rdx		# rdx = tail_len (elements)
	
	cmpq	$0, %rdx
	je	.Lk_done
	
	# Scalar tail loop
	# We need to use the original byte offset for the tail start.
	# We lost it when we shr rax.
	# Let's recalculate: tail_start_bytes = (m - rdx) * 8.
	# Or just use the value before shrink.
	# Let's save it.
	
	# Actually, we can just recompute the address.
	# Tail start element index = m - tail_len.
	# Byte offset = (m - tail_len) * 8.
	
	movq	%r15, %rax		# m
	subq	%rdx, %rax		# m - tail_len
	shlq	$3, %rax		# * 8
	
	vxorps	%xmm5, %xmm5, %xmm5	# tail_sum = 0
	
.Ltail_loop:
	vmovsd	(%r11, %rax), %xmm3
	vmovsd	(%r10, %rax), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	
	addq	$8, %rax
	decq	%rdx
	jnz	.Ltail_loop

.Lk_done:
	# Reduce %ymm0 to scalar in %xmm0
	# %ymm0 has 8 doubles.
	vextractf128	$1, %ymm0, %xmm1	# High 4: [s4, s5, s6, s7]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [s0+s4, s1+s5, s2+s6, s3+s7]
	
	# Reduce %xmm0: [a, b, c, d] -> a+b+c+d
	vshufpd	$0x1, %xmm0, %xmm1	# %xmm1 = [b, a, d, c]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [a+b, a+b, c+d, c+d]
	
	# Add lane 0 and lane 2
	vshufpd	$0x44, %xmm0, %xmm1	# %xmm1 = [c+d, d, a+b, b]?
	# 0x44 = 100100.
	# e0 <- e2 (c+d)
	# e1 <- e3 (d)
	# e2 <- e0 (a+b)
	# e3 <- e1 (b)
	# So %xmm1 = [c+d, d, a+b, b]
	vaddpd	%xmm1, %xmm0, %xmm0	# %xmm0 = [a+b+c+d, ...]
	
	# Add tail sum
	vaddsd	%xmm5, %xmm0, %xmm0	# %xmm0 = total dot product

	# Compute C[i][j] = alpha * dot + beta * C[i][j]
	# Load C[i][j]
	# Address: C_i_ptr + j * 8
	# C_i_ptr is in %r8. j is in %r14.
	vmovsd	(%r8, %r14, 8), %xmm4
	
	# alpha * dot
	# alpha is in %xmm5.
	# Use %xmm3.
	vmulsd	%xmm0, %xmm5, %xmm3	# %xmm3 = alpha * dot
	
	# beta * C
	# beta is in %xmm6.
	# Use %xmm1.
	vmulsd	%xmm4, %xmm6, %xmm1	# %xmm1 = beta * C
	
	# Add
	vaddsd	%xmm1, %xmm3, %xmm3	# %xmm3 = alpha*dot + beta*C
	
	# Store
	vmovsd	%xmm3, (%r8, %r14, 8)

	# Update A_j_ptr
	# A_j_ptr += A_stride
	# A_stride = m * 8
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10
	
	incq	%r14
	jmp	.Lj_loop

.Lnext_i:
	# Update i
	incq	%r13
	cmpq	%r12, %r13
	jge	.Ldone

	# Update A_i_ptr and C_i_ptr
	# A_i_ptr += A_stride
	# C_i_ptr += C_stride
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11
	
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	
	# Reset A_j_ptr to A
	movq	%rbx, %r10

	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
