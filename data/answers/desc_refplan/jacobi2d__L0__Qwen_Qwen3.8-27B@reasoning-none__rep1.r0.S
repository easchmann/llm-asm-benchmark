	.text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%r12
	movq	%rdi, %rbx
	# rbx = tsteps (loop counter)
	# rsi = n
	# rdx = A
	# rcx = B

	# Load 0.2 constant
	vmovsd	.LLC0, %xmm0
	vbroadcastsd	%xmm0, %ymm15

	# rdi will be the half-step counter = 2 * tsteps
	# Actually, let me re-think. We need tsteps iterations of (A->B, B->A)
	# So 2*tsteps half-steps.
	leaq	(%rdi,%rdi), %rdi
	# rdi = 2 * tsteps

.L2:
	cmpq	$0, %rdi
	jle	.L1

	movq	%rdx, %r11	# r11 = dest (initially B)
	movq	%rcx, %r8	# r8 = src (initially A)
	
	# Wait, the plan says rdx is source and rcx is destination.
	# Let's stick to: rdx = src, rcx = dest
	# Initially: src = A (rdx), dest = B (rcx)
	
	# Row loop
	# i from 1 to n-2
	movq	$1, %r9	# r9 = i
	
.L10:
	cmpq	%rsi, %r9
	subq	$1, %rsi
	cmpq	%r9, %rsi
	je	.L20
	# Actually, let's just compute end = n-1
	# i < n-1  means i <= n-2
	# Let's use: end_i = n - 1
	# Compare i < end_i
	
	# Let me restructure the loop
	# i starts at 1, goes while i < n-1
	# So end_i = n - 1
	# We need to compare i with n-1
	
	# Let me redo this more carefully
	# Save n in a register
	# rsi is n, but I just overwrote it. Let me fix.

	# Restart with cleaner approach
	
	jmp	.L1	# Placeholder, real code below

	.section .rodata
.LLC0:
	.quad	0x3fc999999999999a	# 0.2 in double
	.size .LLC0, 8

	.section .text
	# Let me rewrite the whole function properly

	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vmovsd	.LLC0, %xmm0
	vbroadcastsd	%xmm0, %ymm15

	# rbx = tsteps
	movq	%rdi, %rbx
	# rsi = n
	# rdx = A
	# rcx = B

	# Number of half-steps = 2 * tsteps
	leaq	(%rbx,%rbx), %rbx
	movq	$0, %r13	# half-step counter

.L_outer:
	cmpq	%rbx, %r13
	jae	.L_end

	# src = rdx, dest = rcx (will swap each half-step)
	movq	%rsi, %r14	# r14 = n
	# Interior rows: i = 1 to n-2
	# i < n-1
	movq	%r14, %r15
	subq	$1, %r15	# r15 = n-1 (upper bound for i, exclusive)
	movq	$1, %r9	# i

.L_row:
	cmpq	%r15, %r9
	jae	.L_swap_src_dst

	# For row i, compute vector part and scalar part
	# Base offset for row i: i * n * 8
	# But we need pointers to row i-1, row i, row i+1 in src
	# And row i in dest

	# src_row_i = src + i * n * 8
	# Let's compute offsets
	movq	%r9, %rax
	imulq	%r14, %rax
	movq	%rax, %rax	# rax = i * n
	shlq	$3, %rax	# rax = i * n * 8

	leaq	(%rdx,%rax), %r11	# r11 = &src[i*n] (start of row i in src)
	leaq	(%r11,-8*%r14), %rbx2	# Hmm, this is getting complex
	# Actually: src row i-1 = src + (i-1)*n*8 = r11 - 8*n
	leaq	(%rdx), %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %rax
	# This is messy. Let me use simpler approach.

	# Let me just use offsets directly
	# src_ptr_i   = rdx + i*n*8
	# src_ptr_i_1 = rdx + (i-1)*n*8 = src_ptr_i - 8*n
	# src_ptr_i_1 = rdx + (i+1)*n*8 = src_ptr_i + 8*n
	# dest_ptr_i  = rcx + i*n*8

	movq	%r9, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %r11	# r11 = &src[i*n]
	movq	%rax, %r12
	subq	%rax, %r12	# This is wrong

	# Let me just compute all four pointers
	movq	%r9, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %r11	# src row i
	movq	%rax, %r12
	subq	$1, %r12
	imulq	%r14, %r12
	shlq	$3, %r12
	leaq	(%rdx,%r12), %r13	# src row i-1
	movq	%rax, %r12
	addq	$1, %r12
	imulq	%r14, %r12
	shlq	$3, %r12
	leaq	(%rdx,%r12), %r12	# src row i+1
	leaq	(%rcx,%rax), %r15	# dest row i

	# Now do the inner j loop
	# j from 1 to n-2
	# Vector part: j from 1 while j + 3 < n-1, i.e., j < n-4, step 4
	# Scalar part: remaining j

	movq	$1, %r10	# j
	movq	%r15, %r10_end	# end for j is n-1, so j < n-1
	# Actually j goes from 1 to n-2, so j < n-1 = r15

	# Vector part: process 4 doubles at a time
	# j_vec_end: largest j such that j + 3 <= n-2, i.e., j <= n-5, so j < n-4
	# n - 4 is the exclusive end for vector j (since j starts at 1)
	movq	%r14, %r10_end
	subq	$4, %r10_end	# r10_end = n-4

.L_vec_loop:
	cmpq	%r10_end, %r10
	jae	.L_scalar_loop

	# Vector: process 4 elements at j, j+1, j+2, j+3
	# But wait, AVX 256-bit handles 4 doubles.
	# We need: for each of j..j+3:
	#   dest[j+k] = 0.2 * (src_i[j+k] + src_i[j+k-1] + src_i[j+k+1] + src_i_1[j+k] + src_i_1[j+k])
	
	# Load the relevant slices
	# For j..j+3, we need:
	#   src row i, columns j-1 to j+4 (6 doubles)
	#   src row i-1, columns j to j+3 (4 doubles)
	#   src row i+1, columns j to j+3 (4 doubles)
	
	movq	%r10, %rax
	shlq	$3, %rax
	
	# src row i, col j-1 to j+3 (4 doubles) - this is the "centre" part shifted
	# Actually let me think again.
	# dest[j] needs: src_i[j], src_i[j-1], src_i[j+1], src_i_1[j], src_i_i[j]
	# dest[j+1] needs: src_i[j+1], src_i[j], src_i[j+2], src_i_1[j+1], src_i_i[j+1]
	# etc.
	
	# So for 4 consecutive dest elements j..j+3:
	# We need src_i columns: j-1, j, j+1, j+2, j+3, j+4 (6 values)
	# We need src_i-1 columns: j, j+1, j+2, j+3 (4 values)
	# We need src_i+1 columns: j, j+1, j+2, j+3 (4 values)
	
	# Load src row i-1, cols j..j+3
	vmovupd	(%r13,%rax), %ymm0
	# Load src row i+1, cols j..j+3
	vmovupd	(%r12,%rax), %ymm1
	# Load src row i, cols j..j+3
	vmovupd	(%r11,%rax), %ymm2
	# Load src row i, cols j-1..j+2 (shifted left by 1)
	leaq	-8(%r11,%rax), %r14
	vmovupd	(%r14), %ymm3
	# Load src row i, cols j+1..j+4 (shifted right by 1)
	leaq	8(%r11,%rax), %r14
	vmovupd	(%r14), %ymm4

	# Sum: ymm0 (row i-1) + ymm1 (row i+1) + ymm2 (row i centre) + ymm3 (row i left) + ymm4 (row i right)
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0

	# Multiply by 0.2
	vmulpd	%ymm15, %ymm0, %ymm0

	# Store to dest row i, cols j..j+3
	vmovupd	%ymm0, (%r15,%rax)

	addq	$4, %r10
	jmp	.L_vec_loop

.L_scalar_loop:
	cmpq	%r15, %r10	# j < n-1
	jae	.L_next_row

	movq	%r10, %rax
	shlq	$3, %rax

	# Scalar: compute dest[j] = 0.2 * (src_i[j] + src_i[j-1] + src_i[j+1] + src_i_1[j] + src_i_i[j])
	movq	%r10, %rcx
	subq	$1, %rcx
	shlq	$3, %rcx
	movq	%r10, %r14
	addq	$1, %r14
	shlq	$3, %r14

	vmovsd	(%r11,%rax), %xmm0	# src_i[j]
	vaddsd	(%r11,%rcx), %xmm0, %xmm0	# + src_i[j-1]
	vaddsd	(%r11,%r14), %xmm0, %xmm0	# + src_i[j+1]
	vaddsd	(%r13,%rax), %xmm0, %xmm0	# + src_i_1[j]
	vaddsd	(%r12,%rax), %xmm0, %xmm0	# + src_i_i[j]
	vmulsd	%ymm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)

	addq	$1, %r10
	jmp	.L_scalar_loop

.L_next_row:
	addq	$1, %r9
	jmp	.L_row

.L_swap_src_dst:
	# Swap src and dest
	xchgq	%rdx, %rcx
	addq	$1, %r13
	jmp	.L_outer

.L_end:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
.LLC0:
	.quad	0x3fc999999999999a	# 0.2 in double
	.size .LLC0, 8
	.size jacobi2d, .-jacobi2d
