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

	# Save callee-saved XMM registers (128-bit)
	subq	$48, %rsp		# Allocate space for 4 xmm registers (16 bytes each)
	movdqu	%xmm12, (%rsp)
	movdqu	%xmm13, 16(%rsp)
	movdqu	%xmm14, 32(%rsp)
	movdqu	%xmm15, 48(%rsp)

	# Map arguments to convenient registers
	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# m
	movq	%rdx, %r13		# C pointer
	movq	%rcx, %r12		# A pointer

	# Move alpha and beta into callee-saved registers
	vmovsd	%xmm0, %xmm15	# alpha
	vmovsd	%xmm1, %xmm14	# beta

	# Outer loop: i from 0 to n-1
	movq	$0, %r10		# i = 0
.Lloop_i:
	cmpq	%r15, %r10
	je	.Lend_i

	# Compute base pointers for row i
	# A_i = A + i * m * 8
	# C_i = C + i * n * 8
	movq	%r10, %rax
	imulq	%r14, %rax		# rax = i * m
	leaq	(%r12, %rax, 8), %rbx	# rbx = A_i pointer

	movq	%r10, %rax
	imulq	%r15, %rax		# rax = i * n
	leaq	(%r13, %rax, 8), %r8	# r8 = C_i pointer

	# Middle loop: j from 0 to i
	movq	$0, %r9		# j = 0
.Lloop_j:
	cmpq	%r10, %r9
	jg	.Lend_j

	# Compute A_j pointer
	# A_j = A + j * m * 8
	movq	%r9, %rax
	imulq	%r14, %rax
	leaq	(%r12, %rax, 8), %r11	# r11 = A_j pointer

	# Compute C[i, j] address
	# C[i, j] is at C_i + j * 8
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax	# rax = C[i, j] address

	# Initialize accumulator for dot product
	# We will compute sum = sum_{k=0}^{m-1} A[i,k] * A[j,k]
	vpxor	%ymm13, %ymm13		# Vector accumulator (zero out)
	vxorpd	%xmm12, %xmm12		# Scalar accumulator for remainder

	movq	%rbx, %rdi		# rdi = A_i pointer
	movq	%r11, %rsi		# rsi = A_j pointer
	movq	%r14, %rcx		# rcx = m

	# Vectorized dot product for chunks of 8
.Lvec_loop:
	cmpq	$8, %rcx
	jl	.Lscalar_tail
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm13, %ymm13
	addq	$64, %rdi
	addq	$64, %rsi
	subq	$8, %rcx
	jmp	.Lvec_loop

.Lscalar_tail:
	# Handle remaining elements (less than 8)
	jmp	.Lreduce_vec_if_needed
.Lscalar_loop:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jg	.Lscalar_loop

.Lreduce_vec_if_needed:
	# Check if we had any vector iterations (i.e., if the vector part was non-zero)
	# Actually, we always need to add the scalar remainder if any
	cmpq	$0, %rcx
	jle	.Lafter_scalar

	# If we entered .Lscalar_tail, rcx contains the remainder count
	# But wait, the loop above doesn't set up rcx for the scalar loop properly if we jump here
	# Let's restructure: The scalar loop should run 'rcx' times
	# The jump to .Lscalar_tail skips the vector loop.
	# So rcx is still the remainder.
	# We need to run the scalar loop rcx times.
	# However, the previous code jumped directly to .Lscalar_tail from .Lvec_loop.
	# So rcx is the number of remaining elements.
	# We need to loop rcx times.
	# But the code at .Lscalar_loop is unreachable from .Lscalar_tail in the current flow?
	# No, .Lscalar_tail jumps to .Lreduce_vec_if_needed.
	# The scalar loop .Lscalar_loop is only reached if we fall through from .Lscalar_tail?
	# No, .Lscalar_tail has 'jmp .Lreduce_vec_if_needed'.
	# So the scalar loop .Lscalar_loop is never executed in the current flow!
	# This is a bug in the logic.
	
	# Let's fix the flow:
	# If we jump to .Lscalar_tail, we have < 8 elements left.
	# We should process them individually.
	
	# Corrected flow:
	# .Lvec_loop: if rcx < 8, jump to .Lprocess_scalar_tail
	# .Lprocess_scalar_tail:
	#    while (rcx > 0) { load, mul, add, dec }
	# .Lreduce_vec_if_needed:
	#    reduce ymm13, add xmm12.

	# Since I can't easily jump back, let's inline the scalar tail logic here.
	# We know rcx < 8 here.
	# Process rcx elements.
	movq	%rcx, %rax		# Save count in rax
	jmp	.Lscalar_inner

.Lscalar_inner:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jg	.Lscalar_inner

.Lafter_scalar:
	# Now reduce ymm13 to scalar and add to xmm12
	# ymm13 holds 8 doubles (or 0 if no vector iterations)
	# If no vector iterations, ymm13 is 0, so this is safe.
	
	# Horizontal sum of ymm13
	vextractf128	$1, %ymm13, %xmm3	# High 128 bits
	vaddpd	%xmm3, %xmm13, %xmm3	# xmm3 = low + high (now 4 doubles in xmm3)
	
	# Reduce xmm3 (4 doubles)
	vshufpd	$1, %xmm3, %xmm3, %xmm4	# xmm4 = [elem3, elem1, elem3, elem1]
	vaddpd	%xmm4, %xmm3, %xmm3	# xmm3 = [elem0+elem2, elem1+elem3, ...]
	
	# Now xmm3 has [sum01, sum23, ...]
	vshufpd	$1, %xmm3, %xmm3, %xmm4	# xmm4 = [elem1, elem1, elem1, elem1]
	vaddpd	%xmm4, %xmm3, %xmm3	# xmm3 = [sum_all, sum_all, ...]
	
	# Add to scalar accumulator
	vaddsd	%xmm3, %xmm12, %xmm12	# xmm12 = total sum

.Lcompute_c:
	# xmm12 contains sum = sum_{k} A[i,k] * A[j,k]
	# Compute C[i,j] = C[i,j] * beta + alpha * sum

	# Load C[i,j]
	# rax holds C[i,j] address? No, rax was used in scalar_inner.
	# We saved C[i,j] address in %rax before the dot product, but then we used rax for count.
	# Let's re-load or use a different register.
	# We have %r8 = C_i pointer.
	# We have %r9 = j.
	# C[i,j] = C_i + j * 8.
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax	# rax = C[i,j] address again

	vmovsd	(%rax), %xmm0		# Load C[i,j]

	# Multiply by beta
	vmulsd	%xmm14, %xmm0, %xmm0

	# Multiply sum by alpha
	vmulsd	%xmm15, %xmm12, %xmm1	# xmm1 = alpha * sum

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
	vzeroupper
	# Restore callee-saved XMM registers
	movdqu	(%rsp), %xmm12
	movdqu	16(%rsp), %xmm13
	movdqu	32(%rsp), %xmm14
	movdqu	48(%rsp), %xmm15
	addq	$48, %rsp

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
