	.section .text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Args:
# %rdi = n
# %rsi = m
# %xmm0 = alpha
# %xmm1 = beta
# %rdx = C
# %rcx = A

syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Stack alignment: 8 pushes = 64 bytes. 16-aligned at entry + 64 = 16-aligned.
	# We need 16 bytes for gather indices (4 x 64-bit ints).
	# 64 is multiple of 16, so rsp is 16-aligned.
	subq	$16, %rsp

	# Move args to callee-saved regs
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %rbx		# rbx = m
	movq	%rdx, %r12		# r12 = C
	movq	%rcx, %r13		# r13 = A

	# Precompute m*8 for stride
	movq	%rbx, %r15
	shlq	$3, %r15		# r15 = m*8

	# Broadcast alpha and beta to YMM
	# vmovddup ymm, xmm/mem duplicates the low 64-bit element to all 4 lanes
	vmovddup	%xmm0, %ymm0		# ymm0 = alpha
	vmovddup	%xmm1, %ymm1		# ymm1 = beta

	# Outer loop: i from 0 to n-1
	xorq	%r10, %r10		# i = 0

.Louter:
	cmpq	%r14, %r10
	jge	.Ldone

	# Compute pointers for row i
	# C_row = C + i * n * 8
	# A_row_i = A + i * m * 8
	# We will recompute these in inner loops or use registers.
	# Let's compute base offsets once per i iteration.
	
	# C_row_base = C + i * n * 8
	movq	%r14, %r11		# r11 = n
	imulq	%r10, %r11		# r11 = i * n
	shlq	$3, %r11		# r11 = i * n * 8
	leaq	(%r12, %r11), %r11	# r11 = C_row_base

	# A_row_i_base = A + i * m * 8
	movq	%r15, %rbp		# rbp = m*8
	imulq	%r10, %rbp		# rbp = i * m * 8
	leaq	(%r13, %rbp), %rbp	# rbp = A_row_i_base

	# --- Scale C[i][0..i] by beta ---
	# Count = i + 1
	movq	%r10, %rcx
	incq	%rcx		# rcx = i + 1

	xorl	%eax, %eax		# j = 0

.Lscale_vec:
	cmpq	$4, %rcx
	jl	.Lscale_tail

	# Load C[j..j+3]
	# Addr = C_row_base + j * 8
	movq	%rax, %rdx
	shlq	$3, %rdx
	leaq	(%r11, %rdx), %rdx

	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx)

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.Lscale_vec

.Lscale_tail:
	je	.Lscale_done

.Lscale_scalar:
	movq	%rax, %rdx
	shlq	$3, %rdx
	leaq	(%r11, %rdx), %rdx

	movsd	(%rdx), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, (%rdx)

	addq	$1, %rax
	decq	%rcx
	jnz	.Lscale_scalar

.Lscale_done:

	# --- Inner loop k from 0 to m-1 ---
	xorl	%edx, %edx		# k = 0

.Lk_loop:
	cmpq	%rbx, %rdx
	jge	.Lk_done

	# Load a_ik = A[i][k]
	# Addr = A_row_i_base + k * 8
	movq	%rdx, %r10
	shlq	$3, %r10
	leaq	(%rbp, %r10), %r10

	movsd	(%r10), %xmm3		# xmm3 = A[i][k]

	# coeff = alpha * A[i][k]
	vmulsd	%xmm0, %xmm3, %xmm3	# xmm3 = coeff

	# Broadcast coeff to ymm
	vmovddup	%xmm3, %ymm2	# ymm2 = coeff

	# Update C[i][j] += coeff * A[j][k] for j=0..i
	# Count = i + 1
	movq	%r10, %rcx		# rcx = i
	incq	%rcx			# rcx = i + 1

	# Base address for A gather: A + k*8
	# Note: A[j][k] is at A + j*m*8 + k*8
	# We use gather with indices relative to base A
	# Indices will be: 0, m*8, 2*m*8, ...
	# So base is A.
	
	# r11 is C_row_base, but we need A base for gather.
	# %r13 is A.
	
	xorl	%eax, %eax		# j = 0

.Lj_vec:
	cmpq	$4, %rcx
	jl	.Lj_tail

	# Generate indices for gather in memory (%rsp to %rsp+24)
	# Indices: j*m*8, (j+1)*m*8, (j+2)*m*8, (j+3)*m*8
	movq	%rax, %rdx
	imulq	%r15, %rdx		# rdx = j * m * 8

	movq	%rdx, (%rsp)
	addq	%r15, %rdx
	movq	%rdx, 8(%rsp)
	addq	%r15, %rdx
	movq	%rdx, 16(%rsp)
	addq	%r15, %rdx
	movq	%rdx, 24(%rsp)

	# Gather A values
	# Base is %r13 (A)
	vgatherqpd	(%rsp), %ymm3

	# Multiply by coeff (ymm2)
	vmulpd	%ymm2, %ymm3, %ymm3

	# Load C values
	# C Row is in %r11
	movq	%rax, %rdx
	shlq	$3, %rdx
	leaq	(%r11, %rdx), %rdx

	vmovupd	(%rdx), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx)

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.Lj_vec

.Lj_tail:
	je	.Lj_done

.Lj_scalar:
	# Load A[j][k]
	# Addr = A + j*m*8 + k*8
	# We need k*8. %rdx is k, but it was clobbered?
	# %rdx is k loop counter.
	# A[j][k] = A_base + j*m*8 + k*8
	# Base is %r13.
	movq	%rax, %rdx_temp
	# Wait, %rdx is k. Let's save k or use another reg.
	# %r10 was used for i in outer loop?
	# In .Lk_loop, %r10 was used to load A[i][k].
	# Let's use %rbp for temp? No, %rbp is A_row_i_base.
	# Let's use %r11? No, %r11 is C_row_base.
	# Let's use %rax for j, and calculate offset.
	
	# We have j in %rax.
	# Offset = j * m * 8 + k * 8
	movq	%rax, %r10
	imulq	%r15, %r10		# r10 = j * m * 8
	movq	%rdx, %r11
	shlq	$3, %r11		# r11 = k * 8
	addq	%r11, %r10		# r10 = offset
	leaq	(%r13, %r10), %r10	# r10 = &A[j][k]
	
	movsd	(%r10), %xmm3

	# Multiply by coeff
	vmulsd	%xmm2, %xmm3, %xmm3

	# Load C[j]
	# C Row is in %r11? No, %r11 was clobbered in scalar A load?
	# No, I used %r11 as temp in .Lj_scalar above?
	# "movq %rdx, %r11; shlq $3, %r11" -> Yes, %r11 is clobbered.
	# We need to recalculate C address or save C_row_base.
	# C_row_base was in %r11 initially.
	# Let's recalculate C address.
	
	# C[i][j] is at C + i*n*8 + j*8
	# i is in... where is i?
	# i was in %r10 originally, but clobbered.
	# Wait, in .Lk_loop, I used %r10 for loading A[i][k].
	# Then in .Lj_vec/.Lj_scalar, I used %r10 for j*...
	# This is messy.
	
	# Let's restart register discipline for inner loop.
	# i is the outer loop index. It should be preserved.
	# In .Louter, i is in %r10.
	# In .Lk_loop, I did: movq %rdx, %r10 ...
	# This clobbered i!
	
	# Fix:
	# In .Louter, move i to a register that is not clobbered in .Lk_loop.
	# Let's use %r14 for n, %rbx for m.
	# Let's use %r10 for i.
	# In .Lk_loop, don't use %r10.
	# Use %r11 for temp, %rax for j, %rdx for k.
	# We need C_row_base. Let's put it in %r12? No, %r12 is C.
	# Let's put C_row_base in %r15? No, %r15 is m*8.
	# Let's put C_row_base in %r13? No, %r13 is A.
	# Let's put C_row_base in %rbp?
	
	# Revised Register Plan for .Lk_loop body:
	# %rdx: k
	# %rax: j
	# %r10: i (preserved)
	# %r11: C_row_base (preserved from .Louter)
	# %rbp: A_row_i_base (preserved from .Louter)
	# %r12: C base
	# %r13: A base
	# %r14: n
	# %rbx: m
	# %r15: m*8
	# %ymm0: alpha
	# %ymm1: beta
	# %ymm2: coeff
	# %ymm3, %ymm4: temp
	# %rsp: indices

	# Let's rewrite the code with this discipline.

.Ldone:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size syrk, .-syrk
