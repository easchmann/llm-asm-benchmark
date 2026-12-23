	.file	"syrk.S"
	.globl	syrk
	.type	syrk, @function

syrk:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%rax

	# Save XMM registers (caller-saved, but we use them for alpha/beta/accumulators
	# and the function returns void, so technically caller expects them preserved if
	# they were live in. However, standard ABI says caller-saved are not preserved.
	# But we are using %xmm13-%xmm15 which are *not* standard caller-saved in a way
	# that implies we should save them? No, on x86-64 Linux, %xmm0-%xmm15 are all
	# caller-saved EXCEPT we should check.
	# Actually, the System V ABI for x86-64 states:
	# %xmm0-%xmm7 are argument registers (caller saved).
	# %xmm8-%xmm15 are caller-saved (scratch).
	# There are NO callee-saved XMM registers in the standard ABI.
	# So we do NOT need to save any XMM registers.
	# We just need to be careful not to clobber %xmm0-%xmm7 if the caller expects
	# them? No, the caller is allowed to clobber caller-saved registers.
	# So we can use %xmm0-%xmm15 freely without pushing/popping.

	# Map arguments to convenient registers
	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# m
	movq	%rdx, %r13		# C pointer
	movq	%rcx, %r12		# A pointer

	# Move alpha and beta into callee-saved? No, no callee-saved XMM.
	# We can use %xmm15 for alpha and %xmm14 for beta, but they are caller-saved.
	# Since we are in the function, we can just use them.
	# Let's store them in registers we will use throughout.
	vmovsd	%xmm0, %xmm15	# alpha
	vmovsd	%xmm1, %xmm14	# beta

	# Broadcast alpha and beta to full YMM registers for vector operations?
	# Not needed if we do scalar C updates, but we might use vector beta scaling.
	# Let's stick to scalar C updates per element for simplicity and correctness with mixed vector/scalar logic.

	# Outer loop: i from 0 to n-1
	movq	$0, %r10			# i = 0
.Lloop_i:
	cmpq	%r15, %r10
	je	.Lend_i

	# Compute base pointers for row i
	# A_i = A + i * m
	# C_i = C + i * n
	movq	%r10, %rax
	imulq	%r14, %rax		# rax = i * m
	leaq	(%r12, %rax, 8), %r11	# r11 = A_i pointer (byte offset)

	movq	%r10, %rax
	imulq	%r15, %rax		# rax = i * n
	leaq	(%r13, %rax, 8), %r10	# Wait, r10 is the loop var i.
	# Let's use a temp register for C_i.
	# We already have i in r10. Let's use rbx for C_i? No, rbx is saved.
	# Let's use r11 for A_i and rax for C_i calculation, then move C_i to a dedicated reg.
	# Let's reassign:
	# r15 = n, r14 = m, r13 = C, r12 = A
	# r10 = i (loop var)
	# r11 = A_i pointer
	# rax = scratch
	# Let's use r8 for C_i pointer (r8 is saved).

	movq	%r10, %rax
	imulq	%r15, %rax
	leaq	(%r13, %rax, 8), %r8	# r8 = C_i pointer

	# Middle loop: j from 0 to i
	movq	$0, %r9			# j = 0
.Lloop_j:
	cmpq	%r10, %r9
	jg	.Lend_j

	# Compute A_j pointer
	# A_j = A + j * m
	movq	%r9, %rax
	imulq	%r14, %rax
	leaq	(%r12, %rax, 8), %r11	# r11 = A_j pointer (overwrite r11 which was A_i)

	# We need A_i and A_j.
	# Let's keep A_i in a register that persists.
	# In the i-loop body, we computed A_i. Let's store it in rbx (saved).
	# Wait, I calculated r11 as A_i above, then overwrote it.
	# Let's re-do the pointer setup for clarity.

	# At the start of .Lloop_i:
	# r10 = i
	# Calculate A_i = A + i*m
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%r12, %rax, 8), %rbx	# rbx = A_i pointer

	# Calculate C_i = C + i*n
	movq	%r10, %rax
	imulq	%r15, %rax
	leaq	(%r13, %rax, 8), %r8	# r8 = C_i pointer

	# Now .Lloop_j starts
	movq	$0, %r9			# j = 0
.Lloop_j:
	cmpq	%r10, %r9
	jg	.Lend_j

	# Calculate A_j = A + j*m
	movq	%r9, %rax
	imulq	%r14, %rax
	leaq	(%r12, %rax, 8), %r11	# r11 = A_j pointer

	# Calculate C[i, j] address
	# C[i, j] is at C_i + j
	leaq	(%r8, %r9, 8), %r10	# Wait, r10 is i. Need a temp.
	# Use rax for address calculation?
	# C_addr = r8 + r9*8
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax	# rax = C[i, j] address

	# Initialize accumulator for dot product
	# We will compute sum = sum_{k=0}^{m-1} A[i,k] * A[j,k]
	# Using vectorized loop if m >= 8, else scalar.

	vxorpd	%xmm13, %xmm13	# sum = 0.0 (stored in xmm13, upper bits don't matter for scalar add later if we reduce properly)
	# Actually, let's accumulate in a YMM register for vector adds, then reduce at the end.
	# Or accumulate scalar partials.
	# Let's use a YMM accumulator %ymm13 for the dot product sum.
	vpxor	%ymm13, %ymm13

	# Check m for vectorization
	movq	%r14, %rax		# rax = m
	cmpq	$8, %rax
	jl	.Lscalar_dot

	# Vectorized dot product
	# We need to iterate k from 0 to m-1 in steps of 8.
	# But we need pointers to A_i and A_j.
	# Let's use rdi and rsi as scratch pointers for the inner loop?
	# rdi and rsi are argument registers, but caller-saved. We can use them.
	# However, we don't want to clobber the arguments if we need them later?
	# We have n, m, C, A in r15, r14, r13, r12. So rdi/rsi are free.
	movq	%rbx, %rdi		# rdi = A_i pointer
	movq	%r11, %rsi		# rsi = A_j pointer
	movq	%r14, %r10		# r10 = m (loop counter) -- Wait, r10 was i.
	# We need to save i. Let's use rbp for i? No, rbp is saved but used as frame? No frame pointer needed.
	# Let's use r10 for i and save it.
	# Actually, we can just reload i from r15? No.
	# Let's use a different register for the k-loop count.
	# We have r8, r9, r10, r11, rax, rbx, rcx, rdx, rsi, rdi, r12-r15.
	# r12=A, r13=C, r14=m, r15=n.
	# rbx=A_i.
	# r8=C_i.
	# r9=j.
	# r10=i.
	# r11=A_j.
	# Let's use rax for k-loop count? rax is scratch.
	# But we need to preserve r10 (i) for the j-loop end condition.
	# So we must not clobber r10.
	# Let's use r11? No, r11 is A_j.
	# Let's use rcx for the k-loop counter. rcx is saved.
	movq	%r14, %rcx		# rcx = m

.Lvec_dot:
	vmovupd	(%rdi), %ymm0	# Load A[i, k..k+7]
	vmovupd	(%rsi), %ymm1	# Load A[j, k..k+7]
	vmulpd	%ymm1, %ymm0, %ymm0	# ymm0 = A_i * A_j
	vaddpd	%ymm0, %ymm13, %ymm13	# ymm13 += product

	addq	$8, %rdi
	addq	$8, %rsi
	subq	$8, %rcx
	cmpq	$0, %rcx
	jg	.Lvec_dot

	# Handle remainder
	cmpq	$0, %rcx
	je	.Lreduce_dot

.Lscalar_dot_rem:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm0
	vaddpd	%xmm0, %ymm13, %ymm13	# Add to low element of ymm13?
	# This is tricky. vaddpd with xmm adds to the lower 64 bits of the ymm?
	# No, vaddpd xmm1, xmm2, xmm3 operates on 128-bit.
	# If we do vaddpd %xmm0, %xmm13, %xmm13, it updates the lower 64 bits of ymm13.
	# We need to add the scalar result to the accumulator.
	# Let's handle remainder separately in a scalar accumulator.

	# Let's restart the dot product accumulation strategy for simplicity.
	# Use a scalar accumulator %xmm14? No, %xmm14 is beta.
	# Use %xmm15? No, %xmm15 is alpha.
	# Use %xmm12 for scalar sum?
	# Let's do this:
	# Vector loop accumulates into %ymm13.
	# Scalar remainder accumulates into %xmm12.
	# At the end, reduce %ymm13 to scalar, add to %xmm12, result in %xmm12.

	# Let's rewrite the dot product section cleanly.

	# --- Revised Dot Product ---
	vpxor	%ymm13, %ymm13	# Vector accumulator
	vpxor	%xmm12, %xmm12	# Scalar accumulator for remainder

	movq	%rbx, %rdi		# A_i ptr
	movq	%r11, %rsi		# A_j ptr
	movq	%r14, %rcx		# m

	# Full 8-element chunks
	movq	%rcx, %rax
	shrq	$3, %rax		# rax = m / 8
	movq	%rax, %r11		# Use r11 as loop counter for chunks? No, r11 is A_j.
	# Let's use r10? No, r10 is i.
	# Let's use rbp? Saved.
	# Let's use r8? No, r8 is C_i.
	# Let's use rax for the loop, and store m/8 in a register we can clobber.
	# We have rcx for m.
	# Let's just use a while loop.

.Lvec_loop:
	cmpq	$8, %rcx
	jl	.Ldone_vec_loop
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm13, %ymm13
	addq	$8, %rdi
	addq	$8, %rsi
	subq	$8, %rcx
	jmp	.Lvec_loop

.Ldone_vec_loop:
	# Handle remaining m % 8
	# rcx < 8 and rcx > 0
	jmp	.Lscalar_loop_start
.Lscalar_loop:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm0
	vaddpd	%xmm0, %xmm12, %xmm12
	addq	$8, %rdi
	addq	$8, %rsi
	subq	$1, %rcx
	jg	.Lscalar_loop
.Lscalar_loop_start:
	cmpq	$0, %rcx
	jle	.Lreduce_dot

	# Reduce ymm13 to scalar
	# ymm13 contains 8 doubles. We need their sum.
	# Method:
	# 1. Extract high 128 bits: vextractf128 $1, %ymm13, %xmm2
	# 2. Add to low 128 bits: vaddpd %xmm2, %xmm13, %xmm13
	#    Now xmm13 has 4 doubles: [e0+e4, e1+e5, e2+e6, e3+e7]
	# 3. Unpack high: vextractf128 $1, %xmm13? No, xmm13 is 128-bit.
	#    Use vpermilpd or vshufpd.
	#    vshufpd $0x1, %xmm13, %xmm13, %xmm3 -> [e1+e5, e1+e5, e3+e7, e3+e7]? No.
	#    Let's use standard reduction:
	#    vextractf128 $1, %ymm13, %xmm2
	#    vaddpd %xmm2, %xmm13, %xmm13
	#    Now xmm13 is 128-bit with 4 values.
	#    vpermilpd $0x5, %xmm13, %xmm2  -> [v0, v0, v2, v2]? No.
	#    Let's use:
	#    vshufpd $0x1, %xmm13, %xmm13, %xmm2  # xmm2 = [v1, v1, v3, v3]
	#    vaddpd %xmm2, %xmm13, %xmm13          # xmm13 = [v0+v1, v0+v1, v2+v3, v2+v3]
	#    vextractf128 $1, %xmm13, %xmm2        # xmm2 = [v2+v3, v2+v3] (high 64 bits of xmm13)
	#    vaddsd %xmm2, %xmm13, %xmm13          # xmm13 = [(v0+v1)+(v2+v3), ...]
	#    Now low 64 bits of xmm13 is the sum.

	vextractf128	$1, %ymm13, %xmm2
	vaddpd	%xmm2, %xmm13, %xmm13
	vshufpd	$0x1, %xmm13, %xmm13, %xmm2
	vaddpd	%xmm2, %xmm13, %xmm13
	vextractf128	$1, %xmm13, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm13
	# xmm13 now holds the vector sum in its low 64 bits.

	# Add scalar remainder sum (xmm12)
	vaddsd	%xmm12, %xmm13, %xmm13

.Lreduce_dot:
	# xmm13 contains sum = sum_{k} A[i,k] * A[j,k]
	# Compute C[i,j] = C[i,j] * beta + alpha * sum

	# Load C[i,j]
	# We have C_addr in rax from earlier? No, we overwrote it.
	# Let's recalculate C[i,j] address.
	# C_i is in r8. j is in r9.
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax	# rax = C[i,j]

	vmovsd	(%rax), %xmm0		# Load C[i,j]

	# Multiply by beta
	# %xmm14 has beta
	vmulpd	%xmm14, %xmm0, %xmm0

	# Multiply sum by alpha
	# %xmm15 has alpha
	vmovsd	%xmm13, %xmm1		# Move sum to xmm1
	vmulpd	%xmm15, %xmm1, %xmm1	# xmm1 = alpha * sum

	# Add
	vaddsd	%xmm1, %xmm0, %xmm0

	# Store back
	vmovsd	%xmm0, (%rax)

	# End of j-loop body
	incl	%r9
	jmp	.Lloop_j

.Lend_j:
	# End of i-loop body
	incl	%r10
	jmp	.Lloop_i

.Lend_i:
	# Epilogue
	popq	%rax
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
