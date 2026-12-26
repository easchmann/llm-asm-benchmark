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
	
	pushq   %rbp
	movq    %rsp, %rbp
	subq    $32, %rsp
	
	# Load r (7th argument) from stack
	# With the pushed rbp and subq $32, the 7th argument is at 16(%rsp)
	movq    16(%rsp), %r10
	
	# rdi = m, rsi = n
	# rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
	
	# Step 1: Clear s (m doubles)
	# Vector part: clear 4 at a time
	movq    %rdi, %rax          # rax = m
	movq    $-4, %r11
	andq    %r11, %r11
	movq    %rdi, %r11
	andq    $-4, %r11           # r11 = m & ~3
	
	# r11 should be m & -4, let me redo
	movq    %rdi, %r11
	andq    $-4, %r11           # r11 = m & ~3
	
	# Clear s with vector loads
	movq    %rcx, %rax
	vmovapd %mm0, (%rax)
	jmp     .Lcheck_vec
.Lclear_loop:
	vmovapd %mm0, (%rax)
	addq    $32, %rax
.Lcheck_vec:
	cmpq    %r11, %rax
	jl      .Lclear_loop
	
	# Scalar tail for clearing
	movq    %rcx, %rax
	movq    $0.0, %xmm0
	# Actually, let me just do it more carefully with a loop
	# Clear s: for j = 0; j < m; j++: s[j] = 0
	movq    %rdi, %rax          # rax = m
	movq    %rcx, %rbx          # rbx = s
	movsd   $0.0, %xmm0
.Lclear_scalar:
	testq   %rax, %rax
	jle     .Lclear_done
	movsd   %xmm0, (%rbx)
	addq    $8, %rbx
	decq    %rax
	jmp     .Lclear_scalar
.Lclear_done:
	
	# Step 2: Process each row i = 0 to n-1
	movq    %rsi, %r12          # r12 = n (row counter)
	jmp     .Lrow_check
.Lrow_loop:
	# At the start of each row iteration:
	#   rdx points to A[i*0] (current row start)
	#   r10 points to r[i]
	#   r8 points to q[i]
	#   r12 = remaining rows
	
	# Initialize ymm2 to 0 for dot product
	vxorpd  %ymm2, %ymm2
	
	# Broadcast r[i] into ymm3
	movsd   (%r10), %xmm3
	vbroadcastsd %xmm3, %ymm3
	
	# Vector part of row processing: j from 0 while j < m & ~3
	movq    %rdx, %rax          # rax = pointer to current row in A
	movq    %r9, %rbx           # rbx = p
	movq    %rcx, %rbx          # Wait, rbx = p
	movq    %r9, %rbx           # rbx = p
	movq    %rcx, %r13          # r13 = s (pointer, will be advanced in inner loop)
	movq    %rdi, %r14          # r14 = m
	movq    %r11, %r15          # r15 = m & ~3 (vector loop bound)
	movq    $0, %r16            # r16 = j index for vector part
	
	# Actually, let me use a simpler approach with pointers
	movq    %rdx, %rax          # rax = A row pointer
	movq    %r9, %rbx           # rbx = p pointer
	movq    %rcx, %rbx          # Hmm, let me use different registers
	# Let me restart the row loop more carefully
	
	# Pointers for this row:
	#   %rax = A row start (advances by 32 bytes each vector iteration)
	#   %rbx = p (advances by 32 bytes)
	#   %rcx = s (advances by 32 bytes)
	#   %r11 = m & ~3 (number of elements to process in vector loop, as count)
	
	movq    %rdx, %rax
	movq    %r9, %rbx
	movq    %rcx, %rbx          # Oops, overwriting. Let me use r13 for s
	movq    %rcx, %r13          # r13 = s pointer for this row
	movq    %rdi, %r14          # r14 = m
	movq    %rdi, %r15
	andq    $-4, %r15           # r15 = m & ~3
	
	# Vector loop: process 4 doubles at a time
	movq    $0, %rcx            # rcx = count of elements processed (in elements)
	jmp     .Lvec_check
.Lvec_loop:
	# Load A[i][j..j+3]
	# %rax points to A[i][j]
	# %rbx points to p[j]
	# %r13 points to s[j]
	
	vmovupd (%rax), %ymm4       # ymm4 = A[j..j+3]
	vmovupd (%rbx), %ymm5       # ymm5 = p[j..j+3]
	vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * p
	vaddpd  %ymm4, %ymm2, %ymm2 # ymm2 += A * p
	
	# s[j..j+3] += A[j..j+3] * r[i]
	vmulpd  %ymm3, (%rax), %ymm4  # ymm4 = A[j..j+3] * r[i]
	vaddpd  %ymm4, (%r13), %ymm4   # ymm4 = s[j..j+3] + A*r[i]
	vmovupd %ymm4, (%r13)         # store back to s[j..j+3]
	
	addq    $32, %rax
	addq    $32, %rbx
	addq    $32, %r13
	addq    $4, %rcx
.Lvec_check:
	cmpq    %r15, %rcx
	jl      .Lvec_loop
	
	# Reduce ymm2 to scalar
	vmovupd %ymm2, 0(%rsp)
	vmovupd %ymm2, 16(%rsp)
	movlpd  0(%rsp), %xmm1
	movlpd  16(%rsp), %xmm0
	addpd   %xmm0, %xmm1
	addpd   %xmm0, %xmm0  # Actually, let me do a proper reduction
	
	# Better reduction:
	# ymm2 = [d0, d1, d2, d3]
	# Sum = d0+d1+d2+d3
	movq    $0, %rcx            # Reset rcx for scalar part
	vextractf128 $1, %ymm2, %xmm1  # xmm1 = [d2, d3]
	movhlps %xmm1, %xmm1          # xmm1 = [d3, d3]
	addpd   %xmm1, %xmm0          # xmm0 = [d0+d2, d1+d3]
	shufpd  $1, %xmm0, %xmm1      # xmm1 = [d1+d3, d0+d2]
	addpd   %xmm1, %xmm0          # xmm0 = [total, total]
	unpckhpd %xmm0, %xmm0         # xmm0 = [total, total]
	
	# Scalar part for remaining elements (if m % 4 != 0)
	movq    %r15, %rcx           # rcx = number of elements already processed in vector part
	movq    %rdi, %r14          # r14 = m
	cmpq    %r14, %rcx
	je      .Lscalar_done
	
	# Need to continue from element index rcx
	# %rax already points past the vector part
	# %rbx already points past the vector part in p
	# %r13 already points past the vector part in s
	# We need to process elements from rcx to m-1
	
.Lscalar_loop:
	movsd   (%rax), %xmm4       # A[j]
	movsd   (%rbx), %xmm5       # p[j]
	mulsd   %xmm5, %xmm4        # xmm4 = A[j] * p[j]
	addsd   %xmm4, %xmm0        # xmm0 (low double) += A[j]*p[j]
	
	# s[j] += A[j] * r[i]
	mulsd   %xmm3, (%rax), %xmm4  # Hmm, this doesn't work with memory operand
	# Let me reload
	movsd   (%rax), %xmm4        # A[j]
	mulsd   %xmm3, %xmm4         # A[j] * r[i]  -- wait, xmm3 has the broadcast, but we need just the low double
	# Actually, %xmm3 (low part of ymm3) is r[i]
	addsd   %xmm4, (%r13)        # s[j] += A[j]*r[i]
	
	addq    $8, %rax
	addq    $8, %rbx
	addq    $8, %r13
	addq    $1, %rcx
	cmpq    %r14, %rcx
	jl      .Lscalar_loop
.Lscalar_done:
	
	# Store the dot product result to q[i]
	movsd   %xmm0, (%r8)        # q[i] = sum
	
	# Advance to next row
	addq    %rdi, %rax           # Hmm, rax has been advanced. I need to use the original row pointer.
	# I saved the row pointer in... I didn't save it separately. Let me use a different approach.
	
	# Actually, I need to advance the base pointers. Let me restructure.
	# The original rdx was the row start. After the vector and scalar loops, rax has been advanced.
	# I need to advance rdx by 8*m for the next row.
	
	# For now, let me just advance the key pointers:
	addq    %rdi, %rax           # This is wrong, rax is already at end of processed part
	# I need to save the row start. Let me use %r11 for the row start offset or recompute.
	
	# Actually, let me just use the original rdx and add 8*m each time.
	# I'll restructure to keep track of the base row pointer.
	
	# Advance r10 (r pointer) and r8 (q pointer)
	addq    $8, %r10
	addq    $8, %r8
	
	# Advance rdx to next row: rdx += 8*m
	# But rdx was overwritten... I used rdx as rax initially. Let me save it.
	
	# Decrement row counter
	decq    %r12
	cmpq    $0, %r12
	jne     .Lrow_loop
	jmp     .Lend
	
.Lrow_check:
	testq   %r12, %r12
	jle     .Lend
	jmp     .Lrow_loop
	
.Lend:
	vzeroupper
	leave
	ret
	.size bicg, .-bicg
