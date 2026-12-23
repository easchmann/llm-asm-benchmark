	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V calling convention for x86-64:
	# rdi = n (long)
	# alpha (double) - passed in xmm0
	# beta (double) - passed in xmm1
	# rdx = A (const double*)
	# r8  = B (const double*)
	# r9  = tmp (double*)
	# [rsp+8] = x (const double*)
	# [rsp+16] = y (double*)
	#
	# We need to save caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-r11
	# and xmm0-xmm15
	#
	# Strategy:
	# y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
	# 
	# We compute:
	#   tmp[i] = sum_j A[i,j] * x[j]  (dot product of row i of A with x)
	#   y[i] = alpha * tmp[i] + beta * sum_j B[i,j] * x[j]

	# Save caller's stack pointer and set up frame
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all 16 XMM registers (caller-saved)
	# Allocate space: 16 * 16 = 256 bytes, aligned
	subq	$256, %rsp
	movaps	%xmm0, (%rsp)
	movaps	%xmm1, 16(%rsp)
	movaps	%xmm2, 32(%rsp)
	movaps	%xmm3, 48(%rsp)
	movaps	%xmm4, 64(%rsp)
	movaps	%xmm5, 80(%rsp)
	movaps	%xmm6, 96(%rsp)
	movaps	%xmm7, 112(%rsp)
	movaps	%xmm8, 128(%rsp)
	movaps	%xmm9, 144(%rsp)
	movaps	%xmm10, 160(%rsp)
	movaps	%xmm11, 176(%rsp)
	movaps	%xmm12, 192(%rsp)
	movaps	%xmm13, 208(%rsp)
	movaps	%xmm14, 224(%rsp)
	movaps	%xmm15, 240(%rsp)

	# Load x and y pointers from original stack
	# Original stack layout at entry (before pushes):
	#   [rsp+0] = return address
	#   [rsp+8] = x pointer
	#   [rsp+16] = y pointer
	#
	# After pushq %rbp: rsp = old_rsp - 8
	# After pushq rbx, r12, r13, r14, r15: rsp = old_rsp - 8 - 40 = old_rsp - 48
	# After subq $256: rsp = old_rsp - 48 - 256 = old_rsp - 304
	# So old_rsp = rsp + 304
	# x was at old_rsp + 8 = rsp + 312
	# y was at old_rsp + 16 = rsp + 320
	movq	312(%rsp), %r10   # x pointer
	movq	320(%rsp), %r11   # y pointer

	# Assign registers:
	# r12 = n
	# r13 = A
	# r14 = B
	# r15 = tmp
	# xmm12 = alpha
	# xmm13 = beta
	movq	%rdi, %r12       # r12 = n
	movq	%rdx, %r13       # r13 = A
	movq	%r8,  %r14       # r14 = B
	movq	%r9,  %r15       # r15 = tmp

	# Load alpha and beta into dedicated XMM registers
	# alpha was in xmm0, beta was in xmm1 at entry
	# We saved them, so reload from the saved copies
	# Actually, we can just use the current xmm0 and xmm1 since we haven't overwritten them yet
	# Wait, we haven't modified xmm0 and xmm1 yet, so they still hold alpha and beta
	# Let's copy them to xmm12 and xmm13
	movaps	%xmm0, %xmm12   # xmm12 = alpha
	movaps	%xmm1, %xmm13   # xmm13 = beta

	# If n == 0, return (problem says n >= 1, but let's be safe)
	cmpq	$0, %r12
	je	.Ldone

	# First, compute tmp[i] = dot(A[i,:], x) for i in 0..n-1
	movq	$0, %rax         # i = 0
.Lax_loop:
	cmpq	%rax, %r12
	jge	.Lax_done
	# Compute tmp[rax] = sum_j A[rax*n + j] * x[j]
	# A row start: r13 + rax*n*8
	movq	%rax, %rcx
	imulq	%r12, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx       # rcx = &A[i*n]

	# Accumulate dot product
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lax_inner:
	cmpq	%r12, %rdx
	jge	.Lax_inner_done
	# Load A[i*n + j]
	movsd	(%rcx,%rdx,8), %xmm1
	# Load x[j]
	movsd	(%r10,%rdx,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rdx
	jmp	.Lax_inner
.Lax_inner_done:
	# Store tmp[i]
	movsd	%xmm0, (%r15,%rax,8)
	addq	$1, %rax
	jmp	.Lax_loop
.Lax_done:

	# Now compute y[i] = alpha * tmp[i] + beta * dot(B[i,:], x) for i in 0..n-1
	movq	$0, %rax
.Ly_loop:
	cmpq	%rax, %r12
	jge	.Ly_done
	# tmp[i] is at r15 + rax*8
	movsd	(%r15,%rax,8), %xmm0
	# alpha * tmp[i]
	mulsd	%xmm12, %xmm0

	# Compute dot(B[i,:], x)
	# B row start: r14 + rax*n*8
	movq	%rax, %rcx
	imulq	%r12, %rcx
	shlq	$3, %rcx
	addq	%r14, %rcx

	pxor	%xmm1, %xmm1
	movq	$0, %rdx
.Ly_inner:
	cmpq	%r12, %rdx
	jge	.Ly_inner_done
	movsd	(%rcx,%rdx,8), %xmm2
	movsd	(%r10,%rdx,8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	addq	$1, %rdx
	jmp	.Ly_inner
.Ly_inner_done:
	# beta * dot(B[i,:], x)
	mulsd	%xmm13, %xmm1
	# y[i] = alpha*tmp[i] + beta*dot(...)
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r11,%rax,8)
	addq	$1, %rax
	jmp	.Ly_loop
.Ly_done:

.Ldone:
	# Restore XMM registers
	movaps	(%rsp), %xmm0
	movaps	16(%rsp), %xmm1
	movaps	32(%rsp), %xmm2
	movaps	48(%rsp), %xmm3
	movaps	64(%rsp), %xmm4
	movaps	80(%rsp), %xmm5
	movaps	96(%rsp), %xmm6
	movaps	112(%rsp), %xmm7
	movaps	128(%rsp), %xmm8
	movaps	144(%rsp), %xmm9
	movaps	160(%rsp), %xmm10
	movaps	176(%rsp), %xmm11
	movaps	192(%rsp), %xmm12
	movaps	208(%rsp), %xmm13
	movaps	224(%rsp), %xmm14
	movaps	240(%rsp), %xmm15

	addq	$256, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
