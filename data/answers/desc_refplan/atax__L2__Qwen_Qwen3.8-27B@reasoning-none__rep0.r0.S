	.section .text
	.globl atax
	.type atax, @function
	.text

	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# System V ABI:
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp
	#
	# y = A^T (A x)
	# tmp = A x  (length m)
	# y[j] = sum_i A[i][j] * tmp[i]

	.section .text
	.globl atax
	.type atax, @function
	.align 16

atax:
	# Save m, n, A, x, y, tmp
	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	# n is in rsi. We need to clear y first.
	# y has n elements.
	
	# Let's use scratch registers carefully.
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
	# We need to preserve: rdi (m), rsi (n), rdx (A), rcx (x), r8 (y), r9 (tmp)
	# But we can reuse them as long as we save/restore or recompute.
	# Since m and n are used in loops, let's copy them.
	# But wait, we can use r10-r15 for scratch.
	# Let's save the critical pointers in registers we won't clobber easily, 
	# or just reload from stack if needed. But System V says args are in regs.
	# Let's use r10 for m, r11 for n? No, let's just be careful.
	
	# Strategy:
	# 1. Clear y[0..n-1] to 0.
	# 2. For i = 0 to m-1:
	#    tmp[i] = dot(A[i], x)
	# 3. For i = 0 to m-1:
	#    For j = 0 to n-1:
	#       y[j] += A[i][j] * tmp[i]
	#    (This can be combined with step 2: after computing tmp[i], update y immediately)
	#    Actually, y = A^T * tmp. So y[j] += A[i][j] * tmp[i] for each i.
	#    Yes, we can do:
	#    for i in 0..m-1:
	#       s = dot(A[i], x)
	#       tmp[i] = s
	#       for j in 0..n-1:
	#          y[j] += A[i][j] * s
	#       end
	#    end

	# Let's set up:
	# r10 = m (row count)
	# r11 = n (col count)
	# r12 = A pointer (base)
	# r13 = x pointer (base)
	# r14 = y pointer (base)
	# r15 = tmp pointer (base)

	movq	%rdi, %r10		# r10 = m
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = x
	movq	%r8, %r14		# r14 = y
	movq	%r9, %r15		# r15 = tmp

	# 1. Clear y[0..n-1]
	# If n == 0, skip. But n >= 1.
	# We can use vmovapd / vmovsd to clear.
	# Since alignment is not guaranteed (only 8-byte for double), we should use unaligned loads/stores or scalar.
	# For clearing, scalar is simple and safe for small n. For large n, vector is better.
	# Let's do vector for the bulk and scalar for the remainder.
	# n is in r11.
	# Number of 4-doubles = n >> 2
	# Remainder = n & 3

	# Let's clear y.
	# We'll use a loop.
	# Actually, we can just zero out y using a loop with vmovapd if aligned, but it's not guaranteed.
	# Let's use scalar store for the first few, then vector? 
	# Simpler: just use a scalar loop to clear y. n is at runtime. 
	# But for performance, vector is better. Let's do vectorized clearing.
	# We need a zero vector.
	vxorpd %ymm0, %ymm0, %ymm0

	# Clear y: loop over n/4 chunks
	movq	%r11, %rax		# rax = n
	shr	$2, %rax		# rax = n/4 (integer)
	# r14 = y pointer
	# Loop: store 4 zeros at r14, r14 += 32
	# We need to check if rax > 0
	jmp	.Lclear_y_check

.Lclear_y_loop:
	vmovupd	%ymm0, (%r14)	# unaligned store is safe if we only need 32 bytes? 
	# Wait, y is an array of doubles. Is it 32-byte aligned? No guarantee.
	# vmovupd is unaligned store. It's safe.
	addq	$32, %r14
	dec	%rax
.Lclear_y_check:
	cmpq	$0, %rax
	jg	.Lclear_y_loop

	# Now handle the remainder of y clearing (n mod 4 elements)
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	jmp	.Lclear_y_rem_check

.Lclear_y_rem_loop:
	vmovsd	%xmm0, (%r14)	# store one double (lower 32 bits of ymm0 which is zero)
	addq	$8, %r14
	dec	%rax
.Lclear_y_rem_check:
	cmpq	$0, %rax
	jg	.Lclear_y_rem_loop

	# Now y is cleared. r14 is now at end of y, but we need base y again.
	# We saved base y in... wait, we lost it. r14 was modified.
	# We need to recompute or save base y.
	# Let's re-save base y. We had r14 = y.
	# We should have kept a copy. Let's use r16? No, r16 is not standard.
	# Let's just reload y from r8? No, r8 might be clobbered? No, r8 is caller-saved, but we haven't clobbered it yet? 
	# Wait, in the clear loop, we only used r14, rax, r11. r8 is still y.
	# So r8 = y base. Let's reset r14 = r8.
	movq	%r8, %r14		# r14 = y base again

	# 2. Main loop over rows i = 0 to m-1
	# r10 = m
	jmp	.Lrow_loop_check

.Lrow_loop:
	# i is tracked by r12? No, r12 is A base.
	# Let's use a counter for i.
	# Actually, we can just iterate m times.
	# Let's use rax as row index i.
	# We need to compute tmp[i] = dot(A[i], x)
	# A[i] is at A + i*n*8
	# x is at r13

	# Compute dot product: sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# Let's do this with a vectorized dot product.
	# Load 4 doubles from A row, 4 from x, multiply, add.
	# Then sum the lanes.
	
	# Let's set up pointers for the inner dot product loop.
	# rax = i (current row)
	# We need A[i] address: r12 + rax * r11 * 8
	# Let's compute offset.
	movq	%rax, %rbx		# rbx = i
	movq	%r11, %rcx		# rcx = n
	imulq	%rbx, %rcx		# rcx = i*n
	shlq	$3, %rcx		# rcx = i*n*8
	addq	%r12, %rcx		# rcx = A + i*n*8 (start of row i)
	
	# Now, dot product of rcx (A row) and r13 (x)
	# Result in a scalar register, say rdx? No, let's use a float register.
	# We'll use ymm0 for vector accumulation, then reduce to scalar.
	# But we need to be careful with register reuse.
	# Let's use ymm1 for the vector sum.
	vxorpd %ymm1, %ymm1, %ymm1

	# Loop over j in steps of 4
	movq	%r13, %rdx		# rdx = x pointer (current)
	movq	%rcx, %rsi		# rsi = A row pointer (current)
	movq	%r11, %rbp		# rbp = n (for loop count)
	shr	$2, %rbp		# rbp = n/4

	jmp	.Ldot_loop_check

.Ldot_loop:
	vmovupd	(%rsi), %ymm2		# load 4 doubles from A
	vmovupd	(%rdx), %ymm3		# load 4 doubles from x
	vmulpd	%ymm3, %ymm2, %ymm2	# ymm2 = A * x
	vaddpd	%ymm2, %ymm1, %ymm1	# ymm1 += A * x
	addq	$32, %rsi
	addq	$32, %rdx
	dec	%rbp
.Ldot_loop_check:
	cmpq	$0, %rbp
	jg	.Ldot_loop

	# Handle remainder of dot product (n mod 4)
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	jmp	.Ldot_rem_check

.Ldot_rem_loop:
	vmovsd	(%rsi), %xmm4		# load one double from A
	vmovsd	(%rdx), %xmm5		# load one double from x
	vmulsd	%xmm5, %xmm4, %xmm4	# xmm4 = A * x
	vaddsd	%xmm4, %xmm1, %xmm1	# xmm1 (lower) += A * x
	addq	$8, %rsi
	addq	$8, %rdx
	dec	%rax
.Ldot_rem_check:
	cmpq	$0, %rax
	jg	.Ldot_rem_loop

	# Now ymm1 has the vector sum. Reduce to scalar.
	# vaddpd ymm2, ymm1, [upper 128 of ymm1]
	# We need to extract the scalar.
	# Let's do:
	# xmm2 = lower 128 of ymm1
	# xmm3 = upper 128 of ymm1
	# xmm2 += xmm3
	# then sum the two doubles in xmm2.
	
	vmovlpd	%ymm1, %xmm2		# xmm2 = lower 128 bits of ymm1
	vmovhpd	%ymm1, %xmm3		# xmm3 = upper 128 bits of ymm1
	vaddpd	%xmm3, %xmm2, %xmm2	# xmm2 = [s0+s2, s1+s3]
	# Now xmm2 has [sum_even, sum_odd]
	# Add them: 
	# Move [sum_even] to xmm3? No.
	# Let's use a shuffle or just add the two elements.
	# xmm3 = xmm2 with elements swapped? 
	# vshufpd with 01 to swap? 
	# Actually, vaddsd requires scalars.
	# Let's extract the two scalars.
	# movlhps or similar?
	# Simpler: 
	# xmm3 = xmm2
	# vshufpd $1, xmm2, xmm2, xmm3  # swap the two doubles
	# vaddpd xmm2, xmm3, xmm2
	# Then the scalar result is in the lower double of xmm2.
	
	vmovlpd	%xmm2, %xmm3		# copy
	vshufpd	$1, %xmm2, %xmm2, %xmm3	# xmm3 = swapped xmm2
	vaddpd	%xmm3, %xmm2, %xmm2	# xmm2 = [s0+s2+s1+s3, ...]
	
	# Now the total sum is in the lower 64 bits of xmm2.
	# We need to store this to tmp[i].
	# tmp is at r15. tmp[i] is at r15 + i*8.
	# i is in rbx (from earlier).
	
	movq	%rbx, %rax
	shlq	$3, %rax
	addq	%r15, %rax		# rax = &tmp[i]
	vmovsd	%xmm2, (%rax)		# store tmp[i]

	# Now, update y: y[j] += A[i][j] * tmp[i]
	# tmp[i] is in the lower double of xmm2. Let's broadcast it to ymm4.
	vbroadcastsd	%xmm2, %ymm4	# ymm4 = [s, s, s, s]
	
	# Now loop over j again to update y.
	# y is at r14 (base).
	# A row is at rcx (we saved it? No, rcx was used for dot product. We need to recompute or save.)
	# We saved A row start in rcx before the dot loop, but rcx was modified? 
	# In the dot loop, we used rsi for A row. rsi was set to rcx.
	# After the dot loop, rsi is at the end of the A row.
	# We need the start of the A row again.
	# Let's recompute: A row start = r12 + rbx * r11 * 8.
	# Or we can save it. Let's recompute to be safe.
	
	movq	%rbx, %rax
	movq	%r11, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r12, %rcx		# rcx = A row start again

	movq	%r14, %rdx		# rdx = y pointer (current)
	movq	%rcx, %rsi		# rsi = A row pointer (current)
	movq	%r11, %rbp		# rbp = n
	shr	$2, %rbp		# rbp = n/4

	jmp	.Lupdate_y_loop_check

.Lupdate_y_loop:
	vmovupd	(%rsi), %ymm5		# load 4 doubles from A
	vmulpd	%ymm4, %ymm5, %ymm5	# ymm5 = A * s
	vmovupd	(%rdx), %ymm6		# load 4 doubles from y
	vaddpd	%ymm5, %ymm6, %ymm6	# ymm6 = A*s + y
	vmovupd	%ymm6, (%rdx)		# store back to y
	addq	$32, %rsi
	addq	$32, %rdx
	dec	%rbp
.Lupdate_y_loop_check:
	cmpq	$0, %rbp
	jg	.Lupdate_y_loop

	# Handle remainder of y update (n mod 4)
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	jmp	.Lupdate_y_rem_check

.Lupdate_y_rem_loop:
	vmovsd	(%rsi), %xmm7		# load one double from A
	vmulsd	%xmm4, %xmm7, %xmm7	# xmm7 = A * s
	vmovsd	(%rdx), %xmm8		# load one double from y
	vaddsd	%xmm7, %xmm8, %xmm8	# xmm8 = A*s + y
	vmovsd	%xmm8, (%rdx)		# store back to y
	addq	$8, %rsi
	addq	$8, %rdx
	dec	%rax
.Lupdate_y_rem_check:
	cmpq	$0, %rax
	jg	.Lupdate_y_rem_loop

	# End of row i. Increment i.
	# We used rbx for i. Let's increment rbx.
	inc	%rbx
	cmpq	%r10, %rbx		# compare i with m
	jl	.Lrow_loop

	# Done. Clear upper halves of ymm registers.
	vzeroupper
	ret

	.size atax, .-atax
	.ident "GCC: (Ubuntu) 9.2.1"
	.section .note.GNU-stack,"",@progbits
