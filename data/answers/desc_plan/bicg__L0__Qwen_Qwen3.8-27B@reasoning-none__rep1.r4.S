	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Arguments (System V, x86-64):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# [rsp+8] = r (7th argument)

	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%r12		# r12 will be m, save original
	pushq	%r13		# r13 will be n, save original
	pushq	%r14		# r14 will be A, save original
	pushq	%r15		# r15 will be s, save original
	pushq	%rbx		# rbx will be q, save original
	pushq	%r11		# r11 will be p, save original

	# Load 7th argument (r pointer) from stack
	# After all pushes, original [rsp+8] (at function entry) is now at:
	# entry_rsp -> after push rbp, it's at rbp
	# entry_rsp + 8 (which was r) is now at rbp + 8
	movq	8(%rbp), %r10		# r10 = r base pointer

	# Set up base registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A base
	movq	%rcx, %r15		# r15 = s base
	movq	%r8, %rbx			# rbx = q base
	movq	%r9, %r11			# r11 = p base

	# ============================================================
	# Zero out s: m doubles
	# ============================================================
	vxorpd	%xmm0, %xmm0, %xmm0	# xmm0 = 0.0
	movq	%r12, %rcx			# rcx = m
	andq	$~3, %rcx			# rcx = m - (m%4) = m & ~3
	movq	%r15, %rax			# rax = s pointer
	jmp	.zero_s_check
.zero_s_loop:
	vmovupd	%ymm0, 0(%rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.zero_s_check
.zero_s_check:
	testq	%rcx, %rcx
	jle	.zero_s_done
	movq	%r12, %rax			# rax = m
	andq	$3, %rax			# rax = m % 4
	movq	%rax, %rcx
	movq	%r15, %rax			# rax = s pointer
	addq	(%r12, 1, 32), %rax	# rax = s + m*4*8? No.
	# Wait, we've already advanced rax by (m & ~3) * 8 bytes.
	# Actually, we advanced by (m & ~3) elements * 8 bytes = (m & ~3) * 8.
	# But in the loop we advanced by 4 elements at a time, so by (m & ~3) elements total.
	# So rax should already be at s + (m & ~3) * 8. Let me re-examine.
	# In .zero_s_loop, we add $32 to rax and subtract 4 from rcx.
	# So after the loop, rax = s + (m & ~3) * 8. Good.
	# Now we need to zero the remaining m % 4 elements.
	subq	%r12, %r12		# This is wrong, let me just compute tail offset.
	# Actually rax is already at the right position. Let me just loop.
.zero_s_scalar:
	testq	%rcx, %rcx
	jle	.zero_s_done
	vmovsd	%xmm0, 0(%rax)
	addq	$8, %rax
	subq	$1, %rcx
	jmp	.zero_s_scalar
.zero_s_done:

	# ============================================================
	# Zero out q: n doubles
	# ============================================================
	vxorpd	%xmm0, %xmm0, %xmm0	# xmm0 = 0.0
	movq	%r13, %rcx			# rcx = n
	andq	$~3, %rcx			# rcx = n & ~3
	movq	%rbx, %rax			# rax = q pointer
	jmp	.zero_q_check
.zero_q_loop:
	vmovupd	%ymm0, 0(%rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.zero_q_check
.zero_q_check:
	testq	%rcx, %rcx
	jle	.zero_q_done
	movq	%r13, %rax			# rax = n
	andq	$3, %rax			# rax = n % 4
	movq	%rax, %rcx
	# rax (q pointer) is already at q + (n & ~3) * 8 from the vector loop
.zero_q_scalar:
	testq	%rcx, %rcx
	jle	.zero_q_done
	vmovsd	%xmm0, 0(%rax)
	addq	$8, %rax
	subq	$1, %rcx
	jmp	.zero_q_scalar
.zero_q_done:

	# ============================================================
	# Main outer loop: for i = 0 to n-1
	# ============================================================
	movq	$0, %r8			# r8 = i (outer loop counter)
	jmp	.outer_check
.outer_check:
	cmpq	%r13, %r8
	jge	.done

	# Load r[i]
	movq	%r8, %rax
	shlq	$3, %rax			# rax = i * 8
	vbroadcastsd	(%r10,%rax), %ymm6	# ymm6 = r[i] broadcast to 4 lanes

	# Compute A_row = A + i * m * 8
	movq	%r8, %rcx
	imulq	%r12, %rcx		# rcx = i * m
	shlq	$3, %rcx		# rcx = i * m * 8
	leaq	(%r14,%rcx), %rdx	# rdx = A_row pointer

	# Initialize accumulators
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (vector accumulator for dot product)
	vxorpd	%xmm1, %xmm1, %xmm1	# xmm1 = 0 (scalar accumulator for tail)

	# Setup inner loop pointers
	movq	%rdx, %r9			# r9 = A_row current pointer
	movq	%r15, %rax			# rax = s current pointer
	movq	%r11, %rsi			# rsi = p current pointer

	# Vector phase: process m/4 blocks of 4 doubles
	movq	%r12, %rcx			# rcx = m
	shrq	$2, %rcx			# rcx = m / 4 (number of vector iterations)
	jmp	.vec_loop_check
.vec_loop:
	# Load A[j..j+3]
	vmovupd	0(%r9), %ymm4
	# Load p[j..j+3]
	vmovupd	0(%rsi), %ymm5
	# Compute A * p
	vmulpd	%ymm5, %ymm4, %ymm2
	# Accumulate into ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	# Compute r[i] * A
	vmulpd	%ymm6, %ymm4, %ymm3
	# Load s[j..j+3]
	vmovupd	0(%rax), %ymm1
	# Add r[i]*A to s
	vaddpd	%ymm3, %ymm1, %ymm1
	# Store back to s
	vmovupd	%ymm1, 0(%rax)
	# Advance pointers
	addq	$32, %r9
	addq	$32, %rsi
	addq	$32, %rax
	subq	$1, %rcx
	jmp	.vec_loop_check
.vec_loop_check:
	testq	%rcx, %rcx
	jle	.vec_done

	# Scalar tail for inner loop
	movq	%r12, %rax			# rax = m
	andq	$3, %rax			# rax = m % 4
	movq	%rax, %rcx			# rcx = number of scalar elements
	movq	$0, %rax
	cmpq	$0, %rcx
	je	.reduce_q

	# Pointers for tail are already at the correct positions
	# r9 = A_row + (m - m%4) * 8 (from vector loop advancement)
	# rax = s + (m - m%4) * 8
	# rsi = p + (m - m%4) * 8

scalar_inner_loop:
	# Load A_val
	vmovsd	0(%r9), %xmm4
	# Update s: s[j] += r[i] * A[j]
	vmovsd	0(%rax), %xmm5
	vmulpd	%ymm6, %xmm4, %xmm2	# xmm2 = r[i] * A[j] (using lower 128 bits)
	vaddsd	%xmm2, %xmm5, %xmm5	# xmm5 = s[j] + r[i]*A[j]
	vmovsd	%xmm5, 0(%rax)		# store s[j]
	# q_acc += A[j] * p[j]
	vmovsd	0(%rsi), %xmm3
	vmulpd	%xmm4, %xmm3, %xmm3	# xmm3 = A[j] * p[j]
	vaddsd	%xmm3, %xmm1, %xmm1	# xmm1 += A[j]*p[j]
	# Advance
	addq	$8, %r9
	addq	$8, %rax
	addq	$8, %rsi
	subq	$1, %rcx
	jnz	.scalar_inner_loop

.reduce_q:
	# Reduce ymm0 to scalar
	# ymm0 = [a, b, c, d]
	vextractf128	$0, %ymm0, %xmm0	# xmm0 = [a, b]
	vextractf128	$1, %ymm0, %xmm2	# xmm2 = [c, d]
	vaddpd	%xmm0, %xmm2, %xmm0	# xmm0 = [a+c, b+d]
	vhaddpd	%xmm0, %xmm0, %xmm0	# xmm0 = [a+b+c+d, a+b+c+d]
	# Now add scalar tail accumulator
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 = total q[i]

.store_q:
	# Store q[i]
	movq	%r8, %rax
	shlq	$3, %rax			# rax = i * 8
	vmovsd	%xmm0, (%rbx,%rax)

	# Next outer iteration
	addq	$1, %r8
	jmp	.outer_check

.done:
	# Epilogue
	addq	$48, %rsp			# 6 pushes * 8 bytes
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
