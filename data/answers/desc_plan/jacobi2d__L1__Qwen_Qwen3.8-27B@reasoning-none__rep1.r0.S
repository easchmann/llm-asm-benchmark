# x86-64 Linux, AT&T syntax, AVX
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	# Constants in read-only data
	.section	.rodata
.LC0:
	.quad	2.0000000000000000000e-01   # 0.2 as double (approx)

	.text
jacobi2d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save arguments
	movq	%rdi, %r12		# tsteps
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A base
	movq	%rcx, %r15		# B base

	# Load constant 0.2
	vmovsd	.LC0(%rip), %xmm14

	# Compute row stride in bytes: n*8
	leaq	(%r13, %r13*7), %rbx	# rbx = n*8

	# m = n-2 (number of interior rows, also interior cols)
	leaq	-2(%r13), %rax		# rax = m

	# If m == 0, do nothing (but n>=3 so m>=1)
	cmpq	$0, %rax
	je	.Lexit

	# Outer loop counter: tsteps
	movq	%r12, %r8
	jmp	.Lcheck_outer
.Louter_loop:
	# --- Sweep 1: A -> B ---
	movl	$1, %esi		# i = 1
	jmp	.Ls1_row_check
.Ls1_row:
	# Row pointers for source A
	movq	%r14, %rcx		# base A
	imulq	%r13, %rcx		# rcx = i*n  (since %esi = i)
	imulq	$8, %rcx		# rcx = i*n*8
	addq	%r14, %rcx		# rcx = A + i*n*8  -> row_A_curr
	movq	%rcx, %r9		# r9 = row_A_curr
	subq	%rbx, %rcx		# rcx = row_A_prev
	movq	%rcx, %r10		# r10 = row_A_prev
	addq	%rbx, %r9		# r9 = row_A_next (wait, we need to be careful)
	
	# Let's recompute cleanly:
	movq	%esi, %rdx
	imulq	%r13, %rdx		# rdx = i*n
	imulq	$8, %rdx		# rdx = i*n*8
	addq	%r14, %rdx		# rdx = row_A_curr
	movq	%rdx, %r11		# r11 = row_A_curr
	subq	%rbx, %r11		# r11 was overwritten? Let's use different regs
	
	# Clean up register usage for sweep1 row:
	# %r14 = A, %r15 = B, %r13 = n, %rbx = n*8
	# We need:
	#   src_curr, src_prev, src_next (from A)
	#   dst_curr (from B)
	
	# Let me use:
	# %rcx = src_curr (A[i])
	# %rdx = src_prev (A[i-1])
	# %r8  = src_next (A[i+1])  -- wait r8 is outer loop counter
	# Let's save outer counter elsewhere or reload.
	
	# Actually, let's restructure. The outer loop counter is %r12 (tsteps).
	# We can use %r8, %r9, %r10, %r11 for inner pointers.
	
	# Recompute row pointers for sweep 1:
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r14, %rdx		# rdx = A + i*n*8 (src_curr)
	movq	%rdx, %rcx		# rcx = src_curr
	subq	%rbx, %rcx		# rcx = src_prev? No, rdx is src_curr.
	
	# Let's do this properly:
	movq	%esi, %rax		# rax = i
	imulq	%r13, %rax		# rax = i*n
	imulq	$8, %rax		# rax = i*n*8
	addq	%r14, %rax		# rax = src_curr
	subq	%rbx, %rcx		# rcx = src_prev  (but rcx not set yet)
	
	# OK, let me just use explicit register assignments:
	# rax = row offset in bytes for row i in A
	# rbx = n*8 (stride)
	
	movq	%esi, %r8
	imulq	%r13, %r8
	imulq	$8, %r8
	addq	%r14, %r8		# r8 = src_curr (A + i*n*8)
	subq	%rbx, %r9		# r9 = ? (r9 not set)
	
	# I'm getting confused with register reuse. Let me restart the loop body with clear naming.
	
	# For sweep 1 (A->B), at row i (esi):
	#   A_curr  = r14 + i*n*8
	#   A_prev  = A_curr - rbx
	#   A_next  = A_curr + rbx
	#   B_curr  = r15 + i*n*8
	
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r14, %rdx		# rdx = A_curr
	movq	%rdx, %r8		# r8 = A_curr
	subq	%rbx, %r9		# r9 = A_prev  (using r9 as temp for prev)
	movq	%r9, %rcx		# rcx = A_prev
	addq	%rbx, %rdx		# rdx = A_next (reusing rdx)
	
	# Wait, I need A_prev, A_curr, A_next simultaneously. Let's use:
	# r8 = A_curr
	# r9 = A_prev
	# r10 = A_next  (but r10 is callee-saved, already pushed)
	# rcx = B_curr
	
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r14, %rdx		# rdx = A_curr
	movq	%rdx, %r8		# r8 = A_curr
	movq	%rdx, %r9
	subq	%rbx, %r9		# r9 = A_prev
	movq	%r8, %r10
	addq	%rbx, %r10		# r10 = A_next
	
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r15, %rdx		# rdx = B_curr
	movq	%rdx, %rcx		# rcx = B_curr (dest)
	
	# Inner column loop for sweep 1
	movl	$1, %edi		# j = 1
	jmp	.Ls1_col_check
.Ls1_col:
	# Process element (i, j) scalar first (simplest correct approach)
	# B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
	
	# Load values
	# A[i][j] = A_curr + j*8
	# A[i][j-1] = A_curr + (j-1)*8
	# A[i][j+1] = A_curr + (j+1)*8
	# A[i-1][j] = A_prev + j*8
	# A[i+1][j] = A_next + j*8
	
	movl	%edi, %eax		# eax = j
	imulq	$8, %rax		# rax = j*8
	addq	%r8, %rax		# rax = A[i][j]
	
	# Let's load into xmm registers
	# We'll compute sum in xmm0
	# But first, get offsets.
	
	# A_curr + j*8
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%r8, %rax), %rdx	# rdx = &A[i][j]
	vmovsd	0(%rdx), %xmm0	# xmm0 = A[i][j]
	
	# A[i][j-1]
	subq	$8, %rdx
	vmovsd	0(%rdx), %xmm1	# xmm1 = A[i][j-1]
	
	# A[i][j+1]
	addq	$16, %rdx
	vmovsd	0(%rdx), %xmm2	# xmm2 = A[i][j+1]
	
	# A[i-1][j]
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%r9, %rax), %rdx	# rdx = &A[i-1][j]
	vmovsd	0(%rdx), %xmm3	# xmm3 = A[i-1][j]
	
	# A[i+1][j]
	leaq	0(%r10, %rax), %rdx	# rdx = &A[i+1][j]
	vmovsd	0(%rdx), %xmm4	# xmm4 = A[i+1][j]
	
	# Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	
	# Multiply by 0.2
	vmulsd	%xmm14, %xmm0, %xmm0
	
	# Store to B[i][j]
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%rcx, %rax), %rdx	# rdx = &B[i][j]
	vmovsd	%xmm0, 0(%rdx)
	
	# Increment j
	incl	%edi
.Ls1_col_check:
	cmpl	%eax, %edi		# compare j with m (eax = n-2)
	jle	.Ls1_col
	
	# Next row
	incl	%esi
.Ls1_row_check:
	cmpl	%eax, %esi		# compare i with m
	jle	.Ls1_row
	
	# --- Sweep 2: B -> A ---
	movl	$1, %esi		# i = 1
	jmp	.Ls2_row_check
.Ls2_row:
	# Row pointers for source B, dest A
	# B_curr = r15 + i*n*8
	# B_prev = B_curr - rbx
	# B_next = B_curr + rbx
	# A_curr = r14 + i*n*8 (dest)
	
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r15, %rdx		# rdx = B_curr
	movq	%rdx, %r8		# r8 = B_curr (source)
	movq	%rdx, %r9
	subq	%rbx, %r9		# r9 = B_prev
	movq	%r8, %r10
	addq	%rbx, %r10		# r10 = B_next
	
	movq	%esi, %rdx
	imulq	%r13, %rdx
	imulq	$8, %rdx
	addq	%r14, %rdx		# rdx = A_curr (dest)
	movq	%rdx, %rcx		# rcx = A_curr (dest)
	
	movl	$1, %edi		# j = 1
	jmp	.Ls2_col_check
.Ls2_col:
	# A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
	
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%r8, %rax), %rdx	# rdx = &B[i][j]
	vmovsd	0(%rdx), %xmm0	# xmm0 = B[i][j]
	
	subq	$8, %rdx
	vmovsd	0(%rdx), %xmm1	# xmm1 = B[i][j-1]
	
	addq	$16, %rdx
	vmovsd	0(%rdx), %xmm2	# xmm2 = B[i][j+1]
	
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%r9, %rax), %rdx	# rdx = &B[i-1][j]
	vmovsd	0(%rdx), %xmm3	# xmm3 = B[i-1][j]
	
	leaq	0(%r10, %rax), %rdx	# rdx = &B[i+1][j]
	vmovsd	0(%rdx), %xmm4	# xmm4 = B[i+1][j]
	
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	
	vmulsd	%xmm14, %xmm0, %xmm0
	
	movq	%edi, %rax
	imulq	$8, %rax
	leaq	0(%rcx, %rax), %rdx	# rdx = &A[i][j]
	vmovsd	%xmm0, 0(%rdx)
	
	incl	%edi
.Ls2_col_check:
	cmpl	%eax, %edi
	jle	.Ls2_col
	
	incl	%esi
.Ls2_row_check:
	cmpl	%eax, %esi
	jle	.Ls2_row
	
	# Decrement outer counter
	decq	%r12
.Lcheck_outer:
	cmpq	$0, %r12
	jg	.Louter_loop

.Lexit:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
