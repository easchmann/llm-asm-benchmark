	.text
	.globl trmm
	.p2align 4

# trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64 ABI:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r12	# extra save for alignment? No, let's be careful.
	
	# Let me redo this properly
	# We need to save: rbp, rbx, r12, r13, r14, r15
	# That's 6 pushes. rsp changes by 48.
	# Initial rsp is 8 mod 16 (return address). After 6 pushes: 8 + 48 = 56 mod 16 = 8.
	# So we're 8 bytes misaligned. We need to subtract 8 more to align.
	
	# Actually, let me just use a local frame properly.
	# Pop the extra push
	popq	%r12
	
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# 6 pushes: 48 bytes. rsp was 8 mod 16, now 8+48=56 mod 16 = 8.
	# To make 16-byte aligned, subtract 8.
	subq	$8, %rsp
	movq	%rsp, %rbp
	
	# Save alpha
	vmovsd	%xmm0, (%rbp)
	
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = B
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	
	# If m == 0, do nothing (but problem says m >= 1)
	cmpq	$0, %r12
	je	.Lend
	
	# Outer loop: i from m-1 down to 0
	movq	%r12, %rbx
	decq	%rbx
	
.Louter_start:
	cmpq	$-1, %rbx
	jl	.Lend
	
	# Load alpha
	vmovsd	(%rbp), %xmm0
	
	# Inner loop over j: j from 0 to n-1
	movq	$0, %r8
	
.Lj_loop:
	cmpq	%r13, %r8
	je	.Lnext_row
	
	# j = r8
	# Compute offset for B[i][j]: (i*n + j) * 8
	movq	%r13, %r9
	imulq	%rbx, %r9
	addq	%r8, %r9
	shlq	$3, %r9
	leaq	(%r15, %r9), %r9
	
	# acc = B[i][j]
	vmovsd	(%r9), %xmm1
	
	# Inner loop over k: k from i+1 to m-1
	movq	%rbx, %r11
	addq	$1, %r11
	
	cmpq	%r12, %r11
	jge	.Lmultiply_by_alpha	# if k >= m, skip inner loop
	
.Lk_loop:
	# k = r11
	# Load A[k][i]: offset = (k*m + i) * 8
	movq	%r12, %r10
	imulq	%r11, %r10
	addq	%rbx, %r10
	shlq	$3, %r10
	leaq	(%r14, %r10), %r10
	
	vmovsd	(%r10), %xmm2
	
	# Load B[k][j]: offset = (k*n + j) * 8
	movq	%r13, %r10
	imulq	%r11, %r10
	addq	%r8, %r10
	shlq	$3, %r10
	leaq	(%r15, %r10), %r10
	
	vmovsd	(%r10), %xmm3
	
	# acc += A[k][i] * B[k][j]
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	
	# Increment k
	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Lk_loop
	
.Lmultiply_by_alpha:
	# acc *= alpha
	vmulsd	%xmm0, %xmm1, %xmm1
	
	# Store back to B[i][j]
	vmovsd	%xmm1, (%r9)
	
	# Next j
	addq	$1, %r8
	jmp	.Lj_loop
	
.Lnext_row:
	# Decrement i
	decq	%rbx
	jmp	.Louter_start
	
.Lend:
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size trmm, .-trmm
