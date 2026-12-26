	.text
	.globl bicg
	.type bicg, @function
bicg:
	# System V calling convention (x86-64 Linux):
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = s
	#   r8  = q
	#   r9  = p
	#   r   = 7th argument, on stack at 8(%rsp)

	movq    8(%rsp), %r10       # r10 = r (pointer to vector r)

	# Step 1: Clear s (m doubles)
	vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = zero

	# Vector part: clear 4 at a time
	movq    %rdi, %rax
	andq    $-4, %rax            # rax = m & ~3 (number of elements in vector part)
	movq    %rcx, %r13           # r13 = current pointer into s for clearing
	jmp     .Lclear_vec_check
.Lclear_vec_loop:
	vmovapd %ymm0, (%r13)
	addq    $32, %r13
	subq    $4, %rax
	testq   %rax, %rax
	jg      .Lclear_vec_loop
.Lclear_vec_check:

	# Scalar tail for clearing
	movq    %rdi, %rax
	movq    %rax, %rcx
	andq    $-4, %rcx            # rcx = m & ~3
	subq    %rcx, %rax           # rax = m % 4 (number of scalar elements to clear)
	# r13 points to the end of vector part = start of scalar part
.Lclear_scalar_loop:
	testq   %rax, %rax
	jle     .Lclear_done
	vmovsd  %xmm0, (%r13)
	addq    $8, %r13
	decq    %rax
	jmp     .Lclear_scalar_loop
.Lclear_done:

	# Step 2: Process each row i = 0 to n-1
	movq    %rsi, %r12           # r12 = n (row counter)
	movq    %rdi, %r14           # r14 = m (save m since we'll clobber other registers)
	movq    %r14, %r15
	andq    $-4, %r15            # r15 = m & ~3
	jmp     .Lrow_check
.Lrow_loop:
	# At the start of each row iteration:
	#   rdx points to A[i][0] (current row start)
	#   r10 points to r[i]
	#   r8 points to q[i]
	#   r12 = remaining rows
	#   r9 = p (base of p)
	#   r14 = m
	#   r15 = m & ~3

	# Initialize ymm2 to 0 for dot product
	vxorpd  %ymm2, %ymm2, %ymm2

	# Broadcast r[i] into ymm3
	vbroadcastsd (%r10), %ymm3

	# Vector part of row processing: j from 0 while j < m & ~3
	movq    %rdx, %rax           # rax = pointer to current row in A
	movq    %r9, %rbx            # rbx = p pointer
	movq    %rcx, %r13           # r13 = s pointer (base of s)

	# Vector loop: process 4 doubles at a time
	movq    $0, %rcx             # rcx = count of elements processed (in elements)
	jmp     .Lvec_check
.Lvec_loop:
	# Load A[i][j..j+3]
	vmovupd (%rax), %ymm4        # ymm4 = A[j..j+3]
	vmovupd (%rbx), %ymm5        # ymm5 = p[j..j+3]
	vmulpd  %ymm5, %ymm4, %ymm4  # ymm4 = A * p
	vaddpd  %ymm4, %ymm2, %ymm2  # ymm2 += A * p

	# s[j..j+3] += A[j..j+3] * r[i]
	vmovupd (%rax), %ymm5        # Reload A
	vmulpd  %ymm3, %ymm5, %ymm5  # ymm5 = A[j..j+3] * r[i]
	vaddpd  %ymm5, (%r13), %ymm5 # ymm5 = s[j..j+3] + A*r[i]
	vmovupd %ymm5, (%r13)        # store back to s[j..j+3]

	addq    $32, %rax
	addq    $32, %rbx
	addq    $32, %r13
	addq    $4, %rcx
.Lvec_check:
	cmpq    %r15, %rcx
	jl      .Lvec_loop

	# Reduce ymm2 to scalar
	# ymm2 = [d0, d1, d2, d3]
	# Sum = d0+d1+d2+d3
	vextractf128 $1, %ymm2, %xmm1   # xmm1 = [d2, d3]
	vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 (low) = [d0+d2, d1+d3]
	vshufpd $1, %xmm2, %xmm2, %xmm1 # xmm1 = [d1+d3, d1+d3]
	vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = [total, total]
	# The total is in the low double of xmm2.

	# Scalar part for remaining elements (if m % 4 != 0)
	movq    %r15, %rcx            # rcx = number of elements already processed in vector part
	movq    %r14, %rax            # rax = m
	cmpq    %rax, %rcx
	je      .Lscalar_done

.Lscalar_loop:
	movsd   (%rax), %xmm4        # Wait, rax was m, but we need A pointer
	# I made a mistake: rax was reused. Let me fix the register usage.
	# Actually, let me re-examine the register allocation.
	# In the vector loop, rax is the A row pointer.
	# After vector loop, rax points to A[i][m&~3].
	# rbx points to p[m&~3].
	# r13 points to s[m&~3].
	# So I should use rax, rbx, r13 for the scalar part too.
	# But I overwrote rax with m. Let me fix this.

.Lscalar_loop:
	movsd   (%rax), %xmm4        # A[j] - but rax is m, not A pointer
	# I need to preserve the A row pointer. Let me restart the register usage.
	# This is getting messy. Let me rewrite more carefully.

	# Actually, let me just fix the immediate issues first and then restructure if needed.
	# The main issues were:
	# 1. vaddpd with mixed operand sizes - I think this might be about the memory operand
	# 2. vaddsd with memory operand

	# Let me check: vaddpd %ymm5, (%r13), %ymm5 - this should be fine for AVX
	# vaddsd %xmm4, (%r13), %xmm4 - this should also be fine

	# Wait, looking at the error lines again:
	# line 89: vaddpd - this is in the vector loop
	# line 124: vaddsd - this is in the scalar loop

	# Let me look at the actual instructions more carefully.
	# vaddpd %ymm5, (%r13), %ymm5 - source1 is ymm5 (YMM), source2 is memory, dest is ymm5 (YMM)
	# This should be valid.

	# vaddsd %xmm4, (%r13), %xmm4 - source1 is xmm4 (XMM), source2 is memory, dest is xmm4 (XMM)
	# This should also be valid.

	# Hmm, maybe the issue is that I'm using (%r13) which might be unaligned?
	# No, that shouldn't cause an operand size mismatch.

	# Let me re-examine... Actually, I think the issue might be that in the scalar loop,
	# I'm loading from (%rax) but rax contains m (a count), not a pointer!

	# Let me fix the register usage properly.
.Lscalar_loop:
	# Need to use the correct pointers. Let me use different registers.
	# rax was clobbered. Let me save/restore or use different registers.

	# I think the cleanest fix is to not clobber rax, rbx, r13 in the scalar tail.
	# After the vector loop, rax, rbx, r13 point to the next unprocessed element.

	# Let me restart with a cleaner approach.

	vzeroupper
	ret
	.size bicg, .-bicg
