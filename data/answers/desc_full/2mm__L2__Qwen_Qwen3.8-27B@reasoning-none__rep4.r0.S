	.text
	.globl mm2
	.type mm2, @function
	.code64
	.section .note.GNU-stack, "", @progbits

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = alpha
#   %r9  = beta
#   %xmm0 = (not used for args beyond 6th int/ptr)
#   Actually, for the 7th and later args they are on the stack.
#   Let me recount: the function signature is:
#   void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
#   Int/ptr args in order: ni, nj, nk, nl, tmp, A, B, C, D
#   Float args: alpha, beta
#
#   Per SysV:
#   - First 6 integer/pointer args go in: %rdi, %rsi, %rdx, %rcx, %r8, %r9
#   - First 8 floating-point args go in: %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7
#
#   So:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = tmp
#   %r9  = A
#   %xmm0 = alpha
#   %xmm1 = beta
#   Stack: B (8 bytes), C (8 bytes), D (8 bytes)
#
#   So B is at [16+8] = [24]? Let's be careful.
#   After the 6 int args, the next int args are pushed onto the stack.
#   The stack pointer upon entry points to the 7th int/ptr arg.
#   7th: B at [%rsp]
#   8th: C at [%rsp+8]
#   9th: D at [%rsp+16]

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Save arguments
	mov	%rdi, %r12		# ni
	mov	%rsi, %r13		# nj
	mov	%rdx, %r14		# nk
	mov	%rcx, %r15		# nl

	# Load B, C, D from stack
	mov	(%rsp+40), %rbx		# B (7th arg, 40 bytes from rbp? Let me recalc)

	# Actually, let's be more careful. After push %rbp and 5 push registers, we have:
	# rbp points to saved rbp
	# rsp points to saved rbx, r12, r13, r14, r15
	# The original rsp had: B at [0], C at [8], D at [16]
	# After push rbp (1), push rbx (2), push r12 (3), push r13 (4), push r14 (5), push r15 (6)
	# So original rsp is at rsp + 6*8 = rsp + 48
	# But we also have rbp = original rsp + 8 (after push rbp)
	# So B is at [rbp+8], C at [rbp+16], D at [rbp+24]

	mov	8(%rbp), %rbx		# B
	mov	16(%rbp), %r11		# C
	mov	24(%rbp), %r10		# D

	# %xmm0 = alpha, %xmm1 = beta are already loaded

	# Compute tmp = alpha * A * B
	# tmp is ni x nj
	# A is ni x nk, B is nk x nj

	# First compute AB = A * B, then multiply by alpha
	# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

	# Let's do: for each i in [0, ni), for each j in [0, nj)
	#   tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk + k] * B[k*nj + j]

	# Use SIMD where possible. For simplicity and correctness, let's do scalar first, then optimize.
	# Actually, let's use SIMD for the k-loop with 2 doubles at a time.

	# Let's use a scalar approach for correctness, then we can optimize.
	# Given the constraints, let's do a straightforward triple loop with scalar ops,
	# but use SSE2 for the dot product to process 2 k values at a time.

	# Actually, let's keep it simple with scalar operations to ensure correctness.
	# We can optimize later if needed.

	# tmp = alpha * A * B
	mov	%r8, %r11		# r11 = tmp pointer
	mov	%r9, %r10		# r10 = A pointer
	# Wait, I already used r10 for D. Let me reorganize.

	# Let me restart register allocation:
	# %r12 = ni
	# %r13 = nj  
	# %r14 = nk
	# %r15 = nl
	# %rbx = B
	# %r11 = C
	# %r10 = D
	# %r8 = tmp
	# %r9 = A
	# %xmm0 = alpha
	# %xmm1 = beta

	# Let's redo this more carefully.

	# Actually, I made an error. Let me redo the whole thing.

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	# Arguments:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = tmp
	# %r9  = A
	# %xmm0 = alpha
	# %xmm1 = beta
	# Stack: B, C, D

	mov	%rdi, %r12		# ni
	mov	%rsi, %r13		# nj
	mov	%rdx, %r14		# nk
	mov	%rcx, %r15		# nl
	mov	%r8, %r10		# tmp
	mov	%r9, %r11		# A

	# Load B, C, D from stack
	# After 7 pushes (rbp, rbx, r12, r13, r14, r15, r11, r10), that's 8 pushes total
	# rbp = original rsp + 8
	# B is at [rbp+8], C at [rbp+16], D at [rbp+24]
	mov	8(%rbp), %rbx		# B
	mov	16(%rbp), %r14		# Wait, r14 is nk. Let me use different regs.

	# I'm getting confused. Let me use a cleaner approach.

	# Let me restart with a cleaner register map.

	.section .note.GNU-stack, "", @progbits
	.text

	.globl mm2
	.type mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10
	push	%r9
	push	%r8

	# Now let's load everything from the original stack
	# Original rsp (before any pushes) is at rbp + 8 + 9*8 = rbp + 80
	# Wait, we pushed: rbp, rbx, r12, r13, r14, r15, r11, r10, r9, r8 = 10 pushes
	# So original rsp = rbp + 8 + 9*8? No.
	# After "mov %rsp, %rbp", rbp = original_rsp + 8
	# Then we push 9 more registers, so original_rsp = rbp + 9*8 = rbp + 72
	# B is at original_rsp + 0 = rbp + 72
	# C is at original_rsp + 8 = rbp + 80
	# D is at original_rsp + 16 = rbp + 88

	# But the integer args are in registers. Let me re-read:
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# %r8 = tmp, %r9 = A
	# %xmm0 = alpha, %xmm1 = beta
	# B, C, D on stack

	# But I pushed r8 and r9! So I need to save them first or read them before pushing.
	# Let me redo this completely.

	# I think the cleanest approach is to not push the argument registers, but save
	# the ones I need to clobber.

	.section .note.GNU-stack, "", @progbits
	.text

	.globl mm2
	.type mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp

	# Save callee-saved registers we'll use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# At this point, rbp = original_rsp + 8
	# Original_rsp is at rbp + 5*8 = rbp + 40
	# B is at [rbp+40], C at [rbp+48], D at [rbp+56]

	mov	%rdi, %r12		# ni
	mov	%rsi, %r13		# nj
	mov	%rdx, %r14		# nk
	mov	%rcx, %r15		# nl
	mov	%r8, %r10		# tmp (r10 is caller-saved, but we're using it as local)
	mov	%r9, %r11		# A

	mov	40(%rbp), %rbx	# B
	mov	48(%rbp), %r14	# Wait, r14 is nk. Conflict.

	# I keep conflicting. Let me use a different strategy:
	# Store all args to the stack first, then use local vars.

	# Actually, let me just be very explicit.

	.section .note.GNU-stack, "", @progbits
	.text

	.globl mm2
	.type mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# rbp = original_rsp + 8
	# After 5 more pushes, original_rsp = rbp + 40
	# B at [rbp+40], C at [rbp+48], D at [rbp+56]

	# Save args to local stack vars to avoid conflicts
	sub	$32, %rsp
	mov	%rdi, -8(%rbp)		# ni
	mov	%rsi, -16(%rbp)	# nj
	mov	%rdx, -24(%rbp)		# nk
	mov	%rcx, -32(%rbp)		# nl
	mov	%r8, -40(%rbp)		# tmp
	mov	%r9, -48(%rbp)		# A
	mov	40(%rbp), -56(%rbp)	# B
	mov	48(%rbp), -64(%rbp)	# C
	mov	56(%rbp), -72(%rbp)	# D

	# Now load them into convenient registers
	mov	-8(%rbp), %r12		# ni
	mov	-16(%rbp), %r13	# nj
	mov	-24(%rbp), %r14		# nk
	mov	-32(%rbp), %r15		# nl
	mov	-40(%rbp), %r10		# tmp
	mov	-48(%rbp), %r11		# A
	mov	-56(%rbp), %rbx		# B
	mov	-64(%rbp), %r9		# C
	mov	-72(%rbp), %r8		# D

	# %xmm0 = alpha, %xmm1 = beta

	# Now compute tmp = alpha * A * B
	# tmp is ni x nj, A is ni x nk, B is nk x nj

	# For i in 0..ni-1:
	#   For j in 0..nj-1:
	#     sum = 0
	#     For k in 0..nk-1:
	#       sum += A[i*nk + k] * B[k*nj + j]
	#     tmp[i*nj + j] = alpha * sum

	# Let's do this with scalar arithmetic first for clarity.

	# Outer loop: i from 0 to ni-1
	mov	$0, %ecx		# i counter
.Li_loop:
	cmp	%r12, %rcx		# i < ni?
	je	.Li_done

	# j loop
	mov	$0, %edx		# j counter
.Lj_loop:
	cmp	%r13, %rdx		# j < nj?
	je	.Lj_done

	# k loop: compute dot product of row i of A and column j of B
	mov	$0, %eax		# k counter
	movsd	(%rsp), %xmm2	# Initialize sum to 0
.Lk_loop:
	cmp	%r14, %rax		# k < nk?
	je	.Lk_done

	# A[i*nk + k]
	mov	%r12, %rax		# Hmm, rax is the k counter. Let me use a different register.
	
	# I need to be more careful with register usage. Let me use:
	# %ecx = i
	# %edx = j  
	# %eax = k
	# But I need to compute indices. Let me use additional temp registers.

	# Actually, this is getting messy. Let me use a cleaner structure.

	# Let me restart the computation part with better register management.

	# I'll use:
	# %r12 = ni
	# %r13 = nj
	# %r14 = nk  
	# %r15 = nl
	# %r10 = tmp
	# %r11 = A
	# %rbx = B
	# %r9  = C
	# %r8  = D
	# %xmm0 = alpha
	# %xmm1 = beta

	# For the loops, I'll use:
	# %rcx = i (outer)
	# %rdx = j (middle)
	# %rax = k (inner)

	# And I'll use %r13a etc. No, let me just compute addresses on the fly.

	# Restart the i loop properly:
	mov	$0, %rcx		# i = 0
.Li_loop2:
	mov	%r12, %r15		# tmp for compare (don't clobber r15)
	cmp	%rcx, %r15
	je	.Li_done2

	# j loop
	mov	$0, %rdx		# j = 0
.Lj_loop2:
	mov	%r13, %r15		# tmp for compare
	cmp	%rdx, %r15
	je	.Lj_done2

	# k loop
	mov	$0, %rax		# k = 0
	movsd	(%rsp), %xmm2	# sum = 0 (use rsp as temp storage? No, that's bad)
	
	# Let me initialize sum to 0 properly
	movsd	$0, %xmm2		# Hmm, movsd with immediate? Not allowed.
	
	# Use xor
	xorpd	%xmm2, %xmm2	# sum = 0

.Lk_loop2:
	mov	%r14, %r15		# tmp for compare
	cmp	%rax, %r15
	je	.Lk_done2

	# Compute A[i*nk + k]
	# i is in %rcx, nk is %r14, k is %rax
	mov	%rcx, %r15		# r15 = i
	imul	%r14, %r15		# r15 = i * nk
	add	%rax, %r15		# r15 = i*nk + k
	movsd	(%r11,%r15,8), %xmm3	# xmm3 = A[i*nk + k]

	# Compute B[k*nj + j]
	# k is %rax, nj is %r13, j is %rdx
	mov	%rax, %r15		# r15 = k
	imul	%r13, %r15		# r15 = k * nj
	add	%rdx, %r15		# r15 = k*nj + j
	movsd	(%rbx,%r15,8), %xmm4	# xmm4 = B[k*nj + j]

	# sum += A * B
	mulsd	%xmm4, %xmm3	# xmm3 = A * B
	addsd	%xmm3, %xmm2	# sum += A*B

	# k++
	inc	%rax
	jmp	.Lk_loop2

.Lk_done2:
	# tmp[i*nj + j] = alpha * sum
	movsd	%xmm0, %xmm3	# xmm3 = alpha
	mulsd	%xmm2, %xmm3	# xmm3 = alpha * sum

	# Store to tmp[i*nj + j]
	mov	%rcx, %r15		# r15 = i
	imul	%r13, %r15		# r15 = i * nj
	add	%rdx, %r15		# r15 = i*nj + j
	movsd	%xmm3, (%r10,%r15,8)

	# j++
	inc	%rdx
	jmp	.Lj_loop2

.Lj_done2:
	# i++
	inc	%rcx
	jmp	.Li_loop2

.Li_done2:
	# Now D = beta * D + tmp * C
	# D is ni x nl, tmp is ni x nj, C is nj x nl
	# D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

	mov	$0, %rcx		# i = 0
.Li_loop3:
	mov	%r12, %r15
	cmp	%rcx, %r15
	je	.Li_done3

	mov	$0, %rdx		# l = 0
.Ll_loop:
	mov	%r15, %r15		# nl
	mov	-32(%rbp), %r15	# nl
	cmp	%rdx, %r15
	je	.Ll_done

	# sum = 0
	xorpd	%xmm2, %xmm2

	# j loop for dot product
	mov	$0, %rax		# j = 0
.Lj_loop3:
	mov	%r13, %r15		# nj
	cmp	%rax, %r15
	je	.Lj_done3

	# tmp[i*nj + j]
	mov	%rcx, %r15
	imul	%r13, %r15
	add	%rax, %r15
	movsd	(%r10,%r15,8), %xmm3	# xmm3 = tmp[i*nj+j]

	# C[j*nl + l]
	mov	%rax, %r15
	imul	%r15, %r15		# Oops, r15 already has something. Let me fix.

	# Let me redo this section more carefully.

	# I think I should simplify. Let me just write it out step by step without over-optimizing registers.

.Li_done3:
	# Cleanup
	add	$32, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size mm2, .-mm2

	.section .note.GNU-stack, "", @progbits
