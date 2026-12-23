	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V calling convention for x86-64:
	# rdi = n (long)
	# rsi = alpha (double) - passed in xmm0
	# rdx = beta (double) - passed in xmm1
	# rcx = A (const double*)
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
	# We can compute A*x into tmp, then compute B*x and add alpha*tmp + beta*(B*x) into y.
	# Or we can do it in one pass: for each i, accumulate alpha*sum(A[i,j]*x[j]) + beta*sum(B[i,j]*x[j]).
	#
	# Let's do: 
	#   tmp[i] = sum_j A[i,j] * x[j]  (dot product of row i of A with x)
	#   y[i] = alpha * tmp[i] + beta * sum_j B[i,j] * x[j]
	#
	# Actually, let me think about the structure. n can be large. Let's just do simple loops.
	#
	# Save callee-saved registers: rbp, r12-r15
	# We'll use rax, rcx, rdx, rsi, r8, r9, r10, r11, r12, r13, r14, r15 as needed
	# We need to save xmm0-xmm15 as they are caller-saved and we'll use them.
	# Actually, the function is called with alpha in xmm0 and beta in xmm1. We need to preserve those for use, but we also need more xmm registers. Let's save all 16 xmm registers.
	#
	# Stack frame:
	# We need to save x and y pointers from the stack, and save registers.

	# Save caller's stack pointer and set up frame
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all 16 XMM registers (caller-saved)
	subq	$256, %rsp   # 16 * 16 bytes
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

	# Now load x and y pointers from original stack
	# Original stack: [rsp+8]=x, [rsp+16]=y (before our pushes)
	# After push rbp: rsp = old_rsp - 8
	# After push rbx, r12, r13, r14, r15: rsp = old_rsp - 8 - 40 = old_rsp - 48
	# After subq $256: rsp = old_rsp - 48 - 256 = old_rsp - 304
	# So old_rsp = rsp + 304
	# x was at old_rsp + 8 = rsp + 312
	# y was at old_rsp + 16 = rsp + 320
	movq	312(%rsp), %r10   # x pointer
	movq	320(%rsp), %r11   # y pointer

	# rdi = n
	# rcx = A
	# r8 = B
	# r9 = tmp
	# xmm0 = alpha, xmm1 = beta

	movq	%rdi, %r12       # r12 = n (number of rows/cols)
	movq	%rcx, %r13       # r13 = A
	movq	%r8,  %r14       # r14 = B
	movq	%r9,  %r15       # r15 = tmp

	# If n == 0, return (but problem says n >= 1, so we can skip, but let's be safe)
	cmpq	$0, %r12
	je	.Ldone

	# First, compute tmp[i] = dot(A[i,:], x) for i in 0..n-1
	# r15 = tmp, r13 = A, r10 = x, r12 = n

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

	# x is at r10
	movq	$0, %rdx         # j = 0
	pxor	%xmm0, %xmm0     # accumulator... wait, we need alpha and beta saved.
	# Let's use different registers. Let me reorganize.
	# I'll save alpha and beta in dedicated xmm regs first.

	# Actually, let me restart the register usage more carefully.
	# After saving xmm0-xmm15, we can use any of them freely.
	# Let me use:
	#   xmm0 = alpha
	#   xmm1 = beta
	#   xmm2..xmm15 for computation

	# But we already loaded alpha into xmm0 and beta into xmm1 from the input.
	# We saved them, so they're on stack. Let's reload them into xmm0 and xmm1.
	# Actually, we saved xmm0 (which was alpha) at (%rsp) and xmm1 (which was beta) at 16(%rsp).
	# We're about to overwrite xmm0-xmm15, so let's keep alpha in xmm14 and beta in xmm15 to be safe, or just remember they're at specific xmm regs.
	# Let me just use xmm12 for alpha and xmm13 for beta, and use xmm0-xmm11, xmm14, xmm15 for computation.

	movsd	(%rsp), %xmm12     # xmm12 = alpha
	movsd	16(%rsp), %xmm13    # xmm13 = beta

	# Now redo: tmp[i] = dot(A[i,:], x)
	movq	$0, %rax
.Lax_loop2:
	cmpq	%rax, %r12
	jge	.Lax_done
	# rcx = &A[i*n]
	movq	%rax, %rcx
	imulq	%r12, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx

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
	jmp	.Lax_loop2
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
