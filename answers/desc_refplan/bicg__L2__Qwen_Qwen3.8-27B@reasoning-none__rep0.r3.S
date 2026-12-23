	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	#
	# Save caller arguments we need.
	# We use callee-saved registers r12-r15, rbx and must restore them.
	# We also use r10, r11 (caller-saved) freely.
	
	# Save rbx and r12-r15 on stack (they are callee-saved)
	# We'll use r12-r15 and rbx as temporaries, so save/restore.
	# Actually, let's use a simpler approach:
	# Save all 5 callee-saved registers we use.
	# We'll use: r12=m, r13=n, r14=A, r15=s, rbx=q, r11=p, r10=r
	# But r12-r15 and rbx are callee-saved, so we must save/restore.
	
	# Push callee-saved registers we will modify: rbx, r12, r13, r14, r15
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Now load our values into callee-saved regs
	movq	%rdi, %r12      # r12 = m
	movq	%rsi, %r13      # r13 = n
	movq	%rdx, %r14      # r14 = A base
	movq	%rcx, %r15      # r15 = s base
	movq	%r8,  %rbx      # rbx = q base
	movq	%r9,  %r11      # r11 = p base (caller-saved, ok)
	movq	8(%rsp), %r10   # r10 = r base (caller-saved, ok)
	
	# Zero s: zero out m doubles
	# Use a temp pointer in rcx (caller-saved, ok)
	movq	%r15, %rcx      # rcx = current s pointer
	movq	%r12, %rax      # rax = remaining count (m)
	
	# Vector zero: 16 doubles (4 x ymm) at a time
	cmpq	$16, %rax
	jae	.Lzvec_loop
	jmp	.Lzscalar
.Lzvec_loop:
	vpxor	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)
	vmovupd	%ymm0, 32(%rcx)
	vmovupd	%ymm0, 64(%rcx)
	vmovupd	%ymm0, 96(%rcx)
	addq	$128, %rcx
	subq	$16, %rax
	cmpq	$16, %rax
	jge	.Lzvec_loop
.Lzscalar:
	testq	%rax, %rax
	je	.Lzd
	movsd	$0.0, (%rcx)
	addq	$8, %rcx
	subq	$1, %rax
	jmp	.Lzscalar
.Lzd:
	
	# Set up row loop
	# r14 = A base, r13 = n (row count)
	# For each row i:
	#   row_ptr = A + i * m * 8
	#   r[i] = *(r10 + i*8)
	#   q[i] = *(rbx + i*8)
	
	# Use r13 as row counter, decrementing
	# rdx = row pointer, starts at A
	movq	%r14, %rdx
	movq	%r13, %rcx      # rcx = row count (caller-saved)
	
	# If n == 0, skip (but n >= 1)
	testq	%rcx, %rcx
	je	.Ldone
	
.Lrowloop:
	# Process row
	# rdx = pointer to A[i][0]
	# r10 points to r[i]
	# rbx points to q[i]
	
	# Accumulator for dot product (q[i]) in ymm1
	vpxor	%ymm1, %ymm1, %ymm1
	
	# Broadcast r[i]
	movsd	(%r10), %xmm2
	vbroadcastsd	%xmm2, %ymm0   # ymm0 = r[i] broadcast
	
	# Inner loop over columns
	# r12 = m (column count)
	movq	%r12, %rax      # rax = columns remaining
	movq	%r11, %rdi      # rdi = p pointer
	movq	%r15, %rsi      # rsi = s pointer
	movq	%rdx, %r8       # r8 = row pointer (A[i][j])
	
	# Vector inner loop: 4 doubles at a time
	cmpq	$4, %rax
	jae	.Linnervec
	jmp	.Linnerscalar
.Linnervec:
	# Load A[i][j..j+3]
	vmovupd	(%r8), %ymm3
	# Load p[j..j+3]
	vmovupd	(%rdi), %ymm4
	
	# ymm1 += A * p
	vmulpd	%ymm4, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	
	# s[j..j+3] += A * r[i]
	vmulpd	%ymm0, %ymm3, %ymm5   # A * r[i]
	vmovupd	(%rsi), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm6
	vmovupd	%ymm6, (%rsi)
	
	addq	$32, %r8
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Linnervec
	
.Linnerscalar:
	testq	%rax, %rax
	je	.Linnerdone
	# Scalar tail
	movsd	(%r8), %xmm3
	movsd	(%rdi), %xmm4
	mulsd	%xmm4, %xmm3       # A * p
	movsd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm3       # A * r[i] (xmm0 low 64 bits = r[i])
	addsd	(%rsi), %xmm3
	movsd	%xmm3, (%rsi)
	addsd	%xmm5, %xmm1       # accumulate
	addq	$8, %r8
	addq	$8, %rdi
	addq	$8, %rsi
	subq	$1, %rax
	jmp	.Linnerscalar
.Linnerdone:
	
	# Reduce ymm1 to scalar
	vextractf128	$1, %ymm1, %xmm3
	addpd	%xmm3, %xmm1
	unpcklpd	%xmm1, %xmm1
	haddpd	%xmm1, %xmm1
	movsd	%xmm1, (%rbx)
	
	# Advance to next row
	# rdx += m * 8
	movq	%r12, %rax
	leaq	(%rax, %rax, 2), %rax  # rax = 3*m
	addq	%r12, %rax             # rax = 4*m
	shlq	$3, %rax               # rax = 32*m = 4*m*8
	# Hmm, let me just do imul
	# Actually: m*8
	movq	%r12, %rax
	shlq	$3, %rax               # rax = m*8
	addq	%rax, %rdx
	
	addq	$8, %r10
	addq	$8, %rbx
	subq	$1, %rcx
	testq	%rcx, %rcx
	jne	.Lrowloop
	
.Ldone:
	vzeroupper
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size bicg, . - bicg
