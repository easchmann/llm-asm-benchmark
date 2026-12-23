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

# Callee-saved integer registers used:
# %rbx = m
# %r12 = C
# %r13 = A
# %r14 = n (also used as counter i)
# %r15 = temp / stride (m*8)
# %rbp = temp

# XMM/YMM registers (volatile, clobbered):
# %ymm0 = alpha (broadcast)
# %ymm1 = beta (broadcast)
# %ymm2 = coeff (alpha * A[i][k]) broadcast
# %ymm3 = temp
# %ymm4 = temp
# %ymm5 = indices for gather

syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Stack alignment (16-byte aligned at entry, push 8*6=48 bytes, sub 32 for data => total 80, 16-aligned if was 16)
	subq	$32, %rsp

	# Move args to callee-saved regs
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %rbx		# rbx = m
	movq	%rdx, %r12		# r12 = C
	movq	%rcx, %r13		# r13 = A

	# Precompute m*8 for stride
	# We need m*8 as a 64-bit value.
	movq	%rbx, %r15
	shlq	$3, %r15		# r15 = m*8

	# Broadcast alpha and beta to YMM
	# Note: vmovupd xmm->ymm broadcasts the low 128 bits to the high 128 bits.
	# So ymm0 will have alpha in lanes 0,1,2,3 (since alpha is 64-bit, it occupies lane 0 and 1 of the 128-bit part? No.)
	# Actually, a double is 64 bits. XMM has two 64-bit lanes.
	# vmovupd %xmm0, %ymm0 loads %xmm0 into the low 128 bits of %ymm0 and broadcasts it to the high 128 bits?
	# According to Intel docs: "VMOVUPD (128-bit memory/128-bit XMM register to 256-bit YMM register)"
	# "Move unpcked double-precision floating-point values from XMM/mem to YMM. The low 128 bits of YMM are loaded from XMM/mem. The high 128 bits are a copy of the low 128 bits."
	# So %ymm0 will contain [alpha, alpha, alpha, alpha]. Correct.

	vmovupd	%xmm0, %ymm0		# ymm0 = alpha
	vmovupd	%xmm1, %ymm1		# ymm1 = beta

	# Store m*8 on stack for vpbroadcastq
	movq	%r15, -8(%rsp)

	# Outer loop: i from 0 to n-1
	xorq	%r10, %r10		# i = 0

.Louter:
	cmpq	%r14, %r10
	jge	.Ldone

	# Compute pointers for row i
	# C_row = C + i * n * 8
	# A_row_i = A + i * m * 8

	movq	%r14, %r11
	imulq	%r10, %r11		# r11 = i * n
	shlq	$3, %r11		# r11 = i * n * 8
	leaq	(%r12, %r11), %r11	# r11 = C + i*n*8

	movq	%rbx, %r10
	imulq	%r10, %r15		# r15 was m*8, wait.
	# We need i * m * 8.
	# Let's use %rbp for temp.
	movq	%rbx, %rbp
	imulq	%r10, %rbp		# rbp = i * m
	shlq	$3, %rbp		# rbp = i * m * 8
	leaq	(%r13, %rbp), %rbp	# rbp = A + i*m*8

	# --- Scale C[i][0..i] by beta ---
	# Count = i + 1
	movq	%r10, %rcx
	incq	%rcx		# rcx = i+1

	xorq	%r11, %r11		# j = 0 (using r11 as j offset)
	# r11 currently holds C_row pointer? No, I overwrote r11 with the pointer.
	# Let's use %rax for j offset.
	xorl	%eax, %eax		# j = 0

.Lscale_vec:
	cmpq	$4, %rcx
	jl	.Lscale_tail

	# Load C[j..j+3]
	leaq	(%r12, %rax, 8), %rax_tmp? 
	# Need to add C_row base.
	# C_row is in %r11? No, I overwrote r11.
	# Let's re-store C_row to a safe reg.
	# I will use %r11 for C_row.
	# Wait, in the code above:
	# leaq (%r12, %r11), %r11 -> r11 = C_row.
	# So r11 is C_row.
	
	# Address = r11 + rax*8
	leaq	(%r11, %rax, 8), %rax_tmp2? 
	# Can't use temp names.
	# Use %rbp? No, rbp is A_row.
	# Use %rcx? No, rcx is count.
	# Use %rdx? It's an arg, caller saved, can be clobbered.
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
	# A_row_i is in %rbp
	# Address = rbp + k*8
	movq	%rdx, %r10
	shlq	$3, %r10
	leaq	(%rbp, %r10), %r10

	movsd	(%r10), %xmm3		# xmm3 = A[i][k]

	# coeff = alpha * A[i][k]
	# ymm0 has alpha.
	# vmulsd works on low 64 bits.
	vmulsd	%xmm0, %xmm3, %xmm3	# xmm3 = coeff

	# Broadcast coeff to ymm
	# Store to stack and broadcast
	vmovq	%xmm3, -16(%rsp)
	vpbroadcastq	-16(%rsp), %ymm2	# ymm2 = coeff

	# Update C[i][j] += coeff * A[j][k] for j=0..i
	# Count = i + 1
	movq	%r14, %rcx		# This is n! We need i.
	# i is in... wait.
	# i was in %r10 at start of outer loop.
	# I used %r10 for i in .Louter.
	# Then I overwrote %r10 in .Lscale_vec? No, I used %rax for j.
	# But I used %r10 in the pointer calculation:
	# movq %r14, %r11; imulq %r10, %r11
	# movq %rbx, %rbp; imulq %r10, %rbp
	# So %r10 still holds i?
	# Let's check:
	# xorq %r10, %r10 (start)
	# ...
	# movq %r10, %r11; imulq ...
	# movq %rbx, %rbp; imulq %r10, %rbp
	# Yes, %r10 holds i.

	movq	%r10, %rcx
	incq	%rcx			# rcx = i + 1

	# Base address for A gather: A + k*8
	movq	%rdx, %r11
	shlq	$3, %r11
	leaq	(%r13, %r11), %r11	# r11 = A + k*8

	xorl	%eax, %eax		# j = 0

.Lj_vec:
	cmpq	$4, %rcx
	jl	.Lj_tail

	# Generate indices for gather
	# We need to compute addresses for A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]
	# Address = A_base + k*8 + (j + offset) * m * 8
	# We have A_base + k*8 in %r11.
	# We have m*8 in %r15.
	# We have j in %rax.
	
	# Base offset for j
	movq	%rax, %rdx
	imulq	%r15, %rdx		# rdx = j * m * 8
	leaq	(%r11, %rdx), %rdx	# rdx = A + k*8 + j*m*8

	# Store indices to stack (%rsp to %rsp+24)
	movq	%rdx, (%rsp)
	addq	%r15, %rdx
	movq	%rdx, 8(%rsp)
	addq	%r15, %rdx
	movq	%rdx, 16(%rsp)
	addq	%r15, %rdx
	movq	%rdx, 24(%rsp)

	# Gather A values
	vgatherqpd	(%rsp), %ymm3

	# Multiply by coeff (ymm2)
	vmulpd	%ymm2, %ymm3, %ymm3

	# Load C values
	# C_row is in... wait, where is C_row?
	# I used %r11 for C_row earlier.
	# But I just used %r11 for A_base_k.
	# I need to restore C_row or calculate it again.
	# Let's calculate C_row address for j.
	# C_row = C + i*n*8.
	# C is %r12. i is %r10. n is %r14.
	
	movq	%r14, %rdx
	imulq	%r10, %rdx		# rdx = i * n
	shlq	$3, %rdx
	leaq	(%r12, %rdx), %rdx	# rdx = C_row

	# Address = rdx + rax*8
	movq	%rax, %r10		# Use r10 as temp for j*8? No, r10 is i.
	# Use %r15? No, r15 is m*8.
	# Use %rbp? No, rbp is A_row.
	# Use %r11? No, r11 is A_base_k.
	# Let's use %r10 for temp, saving i?
	# I need i later? No, only for count which is in rcx.
	# So I can clobber r10.
	movq	%rax, %r10
	shlq	$3, %r10
	leaq	(%rdx, %r10), %r10	# r10 = C + i*n*8 + j*8

	vmovupd	(%r10), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10)

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.Lj_vec

.Lj_tail:
	je	.Lj_done

.Lj_scalar:
	# Load A[j][k]
	movq	%rax, %rdx
	imulq	%r15, %rdx
	leaq	(%r11, %rdx), %rdx	# r11 is A_base_k
	movsd	(%rdx), %xmm3

	# Multiply by coeff
	vmulsd	%xmm2, %xmm3, %xmm3

	# Load C[j]
	# Calculate C_row again or keep it?
	# Let's calculate.
	movq	%r14, %rdx
	imulq	%r10, %rdx		# r10 is i
	shlq	$3, %rdx
	leaq	(%r12, %rdx), %rdx	# rdx = C_row
	
	movq	%rax, %r10		# temp for j*8
	shlq	$3, %r10
	leaq	(%rdx, %r10), %r10	# r10 = C + ... + j*8

	movsd	(%r10), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%r10)

	addq	$1, %rax
	decq	%rcx
	jnz	.Lj_scalar

.Lj_done:
	addq	$1, %rdx		# k++
	jmp	.Lk_loop

.Lk_done:
	addq	$1, %r10		# i++
	jmp	.Louter

.Ldone:
	addq	$32, %rsp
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
