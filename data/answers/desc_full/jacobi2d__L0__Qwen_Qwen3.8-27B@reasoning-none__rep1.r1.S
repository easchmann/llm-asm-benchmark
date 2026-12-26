	.text
	.globl jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	subq	$16, %rsp

	movq	%rdi, %r12         # r12 = tsteps
	movq	%rsi, %r13         # r13 = n
	movq	%rdx, %r14         # r14 = A
	movq	%rcx, %r15         # r15 = B

	# stride_bytes = n * 8
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r11         # r11 = n * 8 (stride in bytes)

	# Load constant 0.2 into xmm0
	# 0.2 as double = 0x3FC999999999999A
	movq	$0x3FC999999999999A, %rax
	movd	%rax, %xmm0

	# Compute n_minus_1
	movq	%r13, %rax
	decq	%rax
	movq	%rax, %r9          # r9 = n - 1

.Ltime_loop:
	cmpq	$0, %r12
	jle	.Ldone

	# ---- Pass 1: B[i,j] = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ----
	movl	$1, %eax           # i = 1 (use eax/eax to avoid register suffix issues)
.Lpass1:
	cmpl	%r9d, %eax
	jge	.Lpass1_done

	# r8 = i * stride_bytes
	imulq	%r11, %rax, %r8    # r8 = i * (n*8)

	# Compute pointers to rows
	# r10 = &A[i*n]  (we'll use r10 for A row i base)
	leaq	(%r14, %r8, 1), %r10
	# &A[(i-1)*n]
	leaq	(%r10, -%r11, 1), %r8  # reuse r8 for A[(i-1)*n]
	# &A[(i+1)*n]
	leaq	(%r10, %r11, 1), %rbx  # rbx = &A[(i+1)*n]
	# &B[i*n]
	leaq	(%r15, %r8, 1), %r9    # wait, r9 is n-1. Let me use different regs.

	# Let me redo: I need careful register management.
	# Available: r8, r9, r10, r11, r12, r13, r14, r15, rbx, rax
	# r11 = stride, r12 = tsteps remaining, r13 = n, r14 = A, r15 = B
	# r9 = n-1 (outer loop bound)
	
	# For inner loop:
	#   Need: base of A row i, base of A row i-1, base of A row i+1, base of B row i
	#   j counter, and j*8 offset

	# Let me use:
	#   r8  = &A[i*n]
	#   r10 = &A[(i-1)*n]
	#   rbx = &A[(i+1)*n]
	#   r9  = &B[i*n]  (save n-1 elsewhere or recompute)
	
	# Actually r9 holds n-1. Let me save n-1 to a local variable on stack.
	# Or better, just recompute n-1 each time it's needed, or use a different approach.

	# Let me restructure: save n-1 in a dedicated register that I don't clobber.
	# I'll use r10 for n-1 permanently in the outer loop, and use other regs for inner.

	# Reset: let me use r10 = n-1 for outer loop bounds
	# And use r8, r9, rbx for row pointers in inner loop

	# Recompute n-1:
	# Actually I already have it. Let me just be more careful.

	# I'll store n_minus_1 in a local stack variable to preserve it.
	# Actually, let me just use a simpler approach: use r10 for the i loop counter
	# and compare against n-1 which I recompute or keep in a register I don't clobber.

	# New plan: keep r9 = n-1. For row pointers, use r8, rbx, and compute B base with lea.

	# r8 = &A[i*n]
	leaq	(%r14, %r8, 1), %r8   # r8 = A + i*stride
	# Wait, r8 was i*stride. So:
	# r8 = i * stride (from imul)
	# Let me reload properly:

	# Start over for pass 1 inner setup:
	# r8 = i * stride_bytes (already computed)
	
	# &A[i*n]:
	leaq	(%r14, %r8, 1), %r10   # r10 = &A[i*n]
	# &A[(i-1)*n]:
	leaq	(%r10, -%r11, 1), %rbx # rbx = &A[(i-1)*n]
	# &A[(i+1)*n]:
	leaq	(%r10, %r11, 1), %r8   # r8 = &A[(i+1)*n]
	# &B[i*n]:
	leaq	(%r15, %r11, 1), %r9   # Oops, r11 is stride, not i*stride.

	# I'm getting confused. Let me be very explicit:
	# row_offset = i * n * 8 bytes = i * r11 (where r11 = n*8)
	# So &A[i*n] = r14 + i*r11
	# &A[(i-1)*n] = r14 + (i-1)*r11 = r14 + i*r11 - r11
	# &A[(i+1)*n] = r14 + (i+1)*r11 = r14 + i*r11 + r11
	# &B[i*n] = r15 + i*r11

	# Let me compute i*r11 first:
	imulq	%r11, %rax, %r8    # r8 = i * r11

	# &A[i*n] = r14 + r8
	leaq	(%r14, %r8, 1), %r10
	# &A[(i-1)*n] = r10 - r11
	leaq	(%r10, -%r11, 1), %rbx
	# &A[(i+1)*n] = r10 + r11
	leaq	(%r10, %r11, 1), %r8
	# &B[i*n] = r15 + r11*... no, r15 + (i*r11)
	# But r8 is now &A[(i+1)*n] = r14 + i*r11 + r11
	# I need i*r11 again. Let me save it.

	# This is getting messy. Let me use a cleaner register allocation:
	# Save i*r11 in a register, then derive all pointers from it.

	# Redo pass 1 with cleaner approach:
	movl	$1, %eax
.Lpass1_v2:
	cmpl	%r9d, %eax
	jge	.Lpass1_done

	# r8 = i * r11
	imulq	%r11, %rax, %r8    # r8 = i * (n*8)

	# r10 = &A[i*n] = r14 + r8
	leaq	(%r14, %r8, 1), %r10
	# rbx = &A[(i-1)*n] = r10 - r11
	leaq	(%r10, -%r11, 1), %rbx
	# r8 = &A[(i+1)*n] = r10 + r11  (reuse r8, we don't need i*r11 anymore)
	leaq	(%r10, %r11, 1), %r8
	# r9 = &B[i*n] = r15 + (i*r11)  -- but we overwrote r8. Need i*r11.
	# Let me save i*r11 separately. Use r12? No, r12 = tsteps.
	# Use a stack slot or recompute. Let's recompute:
	# Actually, &B[i*n] = r15 + i*r11. We can compute it as r15 + (r10 - r14)
	# r10 - r14 = i*r11
	# So &B[i*n] = r15 + (r10 - r14)
	# Let me just use: leaq with the same offset.
	# &B[i*n] = r15 + i*r11. Since r10 = r14 + i*r11, i*r11 = r10 - r14.
	# We can't easily do r15 + (r10 - r14) in one lea.
	# Let me just recompute i*r11:
	# Actually, I'll save i*r11 in a different way. Let me use r12... no.
	
	# Simplest: just compute &B[i*n] = r15 + i*r11 by noting that the offset from A[i*n] to B[i*n] is (r15 - r14) + i*(0) ... no.
	# B[i*n] is at r15 + i*n*8 = r15 + i*r11
	# A[i*n] is at r14 + i*r11
	# So B[i*n] = A[i*n] + (r15 - r14)
	# leaq	(%r10, %rdx, 1), ... no.
	
	# OK let me just recompute i*r11 for B:
	# I'll use a temporary. Let me push/pop or use another reg.
	# I have r9 = n-1 which I need for loop bound.
	# Let me save n-1 on the stack.

	# Actually, let me just restructure to not clobber the loop bound register.
	# I'll use r10 for the i loop and compare with a value stored on stack.

	# You know what, let me just write it carefully with explicit register usage.
	# I'll save n_minus_1 in a local variable on the stack.

.Lpass1_clean:
	# i is in %eax
	# r11 = stride, r14 = A, r15 = B
	# r12 = tsteps, r13 = n
	# r9 currently holds n-1, but I'll recompute it as needed or save it.

	# For this iteration:
	# Compute i*r11 -> store in r8
	imulq	%r11, %rax, %r8

	# r10 = &A[i*n] = r14 + r8
	leaq	(%r14, %r8, 1), %r10
	# rbx = &A[(i-1)*n] = r10 - r11
	leaq	(%r10, -%r11, 1), %rbx
	# r8 = &A[(i+1)*n] = r10 + r11
	leaq	(%r10, %r11, 1), %r8
	# &B[i*n] = r15 + (r10 - r14)
	# Compute offset = r10 - r14, then &B[i*n] = r15 + offset
	# In assembly: we can do lea with (r15, reg, 1) but we need the offset value.
	# offset = r10 - r14. Let me compute it:
	# Actually, since r10 = r14 + i*r11, and r8 = i*r11 (before overwrite),
	# let me save r8 before overwriting.

	# Let me redo: save i*r11 in r12? No.
	# I'll use a different approach: compute all four row pointers using i*r11.

	# Let me save i*r11 in a register that I don't need otherwise.
	# After computing i*r11 in r8, I can use:
	# r10 = r14 + r8   (A row i)
	# rbx = r14 + r8 - r11 (A row i-1)
	# r8  = r14 + r8 + r11 (A row i+1) -- overwrites r8
	# For B row i: r15 + (i*r11) = r15 + (r10 - r14)
	# Let me compute B row i before overwriting r8.

	# Revised:
	imulq	%r11, %rax, %r8    # r8 = i*r11
	leaq	(%r14, %r8, 1), %r10   # r10 = &A[i*n]
	leaq	(%r10, -%r11, 1), %rbx # rbx = &A[(i-1)*n]
	leaq	(%r15, %r8, 1), %r9    # r9 = &B[i*n]
	leaq	(%r10, %r11, 1), %r8   # r8 = &A[(i+1)*n]
	
	# Now:
	# r10 = &A[i*n]
	# rbx = &A[(i-1)*n]
	# r8  = &A[(i+1)*n]
	# r9  = &B[i*n]
	# r11 = stride
	# r14 = A, r15 = B, r12 = tsteps, r13 = n

	# Inner loop: j from 1 to n-2
	movl	$1, %ecx
.Lpass1_inner:
	# Check j < n-1
	# n-1 = r13 - 1
	leaq	-1(%r13), %r11     # Temporarily use r11? No, r11 is stride.
	# Let me use: cmpl with (n-1) computed on the fly
	movl	%r13d, %r11d       # r11 = n (temp)
	decl	%r11d               # r11 = n-1
	cmpl	%r11d, %ecx
	jge	.Lpass1_row_done

	# j*8 offset
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8

	# Load 5 values from A:
	# A[i,j-1] = r10 + j*8 - 8
	# A[i,j]   = r10 + j*8
	# A[i,j+1] = r10 + j*8 + 8
	# A[i-1,j] = rbx + j*8
	# A[i+1,j] = r8  + j*8

	movsd	-8(%r10, %rax, 1), %xmm2   # A[i,j-1]
	movsd	(%r10, %rax, 1), %xmm3     # A[i,j]
	movsd	8(%r10, %rax, 1), %xmm4    # A[i,j+1]
	movsd	(%rbx, %rax, 1), %xmm5     # A[i-1,j]
	movsd	(%r8, %rax, 1), %xmm6      # A[i+1,j]

	# Sum
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	# Multiply by 0.2
	mulsd	%xmm0, %xmm2

	# Store to B[i,j]
	movsd	%xmm2, (%r9, %rax, 1)

	incl	%ecx
	jmp	.Lpass1_inner

.Lpass1_row_done:
	incl	%eax
	jmp	.Lpass1_clean

.Lpass1_done:
	# ---- Pass 2: A[i,j] = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ----
	movl	$1, %eax
.Lpass2_clean:
	cmpl	%r9d, %eax
	jge	.Lpass2_done

	# r8 = i*r11
	imulq	%r11, %rax, %r8

	leaq	(%r15, %r8, 1), %r10   # r10 = &B[i*n]
	leaq	(%r10, -%r11, 1), %rbx # rbx = &B[(i-1)*n]
	leaq	(%r14, %r8, 1), %r9    # r9 = &A[i*n] (output)
	leaq	(%r10, %r11, 1), %r8   # r8 = &B[(i+1)*n]

	movl	$1, %ecx
.Lpass2_inner:
	movl	%r13d, %r11d
	decl	%r11d
	cmpl	%r11d, %ecx
	jge	.Lpass2_row_done

	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8

	movsd	-8(%r10, %rax, 1), %xmm2   # B[i,j-1]
	movsd	(%r10, %rax, 1), %xmm3     # B[i,j]
	movsd	8(%r10, %rax, 1), %xmm4    # B[i,j+1]
	movsd	(%rbx, %rax, 1), %xmm5     # B[i-1,j]
	movsd	(%r8, %rax, 1), %xmm6      # B[i+1,j]

	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	mulsd	%xmm0, %xmm2

	movsd	%xmm2, (%r9, %rax, 1)

	incl	%ecx
	jmp	.Lpass2_inner

.Lpass2_row_done:
	incl	%eax
	jmp	.Lpass2_clean

.Lpass2_done:
	# End of one time step
	decq	%r12
	jmp	.Ltime_loop

.Ldone:
	addq	$16, %rsp
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
