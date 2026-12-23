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
	vxorpd  %ymm0, %ymm0        # ymm0 = zero

	# Vector part: clear 4 at a time
	movq    %rdi, %rax
	andq    $-4, %rax           # rax = m & ~3 (number of elements in vector part)
	jmp     .Lclear_vec_check
.Lclear_vec_loop:
	vmovapd %ymm0, (%rcx)
	addq    $32, %rcx
	subq    $4, %rax
	testq   %rax, %rax
	jg      .Lclear_vec_loop
.Lclear_vec_check:

	# Scalar tail for clearing
	movq    %rdi, %rax
	movq    %rax, %rcx
	andq    $-4, %rcx           # rcx = m & ~3
	subq    %rcx, %rax          # rax = m % 4 (number of scalar elements to clear)
	# rcx should point to the end of vector part = start of scalar part
	# rcx was advanced in the vector loop. If vector loop ran, rcx = s_base + 32*(m&~3)/4 = s_base + 8*(m&~3)
	# If vector loop didn't run, rcx = s_base
	# So rcx already points to the scalar part start
.Lclear_scalar_loop:
	testq   %rax, %rax
	jle     .Lclear_done
	movsd   %xmm0, (%rcx)
	addq    $8, %rcx
	decq    %rax
	jmp     .Lclear_scalar_loop
.Lclear_done:

	# Step 2: Process each row i = 0 to n-1
	movq    %rsi, %r12          # r12 = n (row counter)
	jmp     .Lrow_check
.Lrow_loop:
	# At the start of each row iteration:
	#   rdx points to A[i][0] (current row start)
	#   r10 points to r[i]
	#   r8 points to q[i]
	#   r12 = remaining rows
	#   rcx = pointer to s (base of s, since we process all of s for each row)
	#   r9 = p (base of p)
	#   rdi = m

	# Initialize ymm2 to 0 for dot product
	vxorpd  %ymm2, %ymm2

	# Broadcast r[i] into ymm3
	movsd   (%r10), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Vector part of row processing: j from 0 while j < m & ~3
	movq    %rdx, %rax          # rax = pointer to current row in A
	movq    %r9, %rbx           # rbx = p pointer
	movq    %rcx, %r13          # r13 = s pointer (base of s)
	movq    %rdi, %r15
	andq    $-4, %r15           # r15 = m & ~3 (number of elements in vector part)

	# Vector loop: process 4 doubles at a time
	movq    $0, %rcx            # rcx = count of elements processed (in elements)
	jmp     .Lvec_check
.Lvec_loop:
	# Load A[i][j..j+3]
	vmovupd (%rax), %ymm4       # ymm4 = A[j..j+3]
	vmovupd (%rbx), %ymm5       # ymm5 = p[j..j+3]
	vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * p
	vaddpd  %ymm4, %ymm2, %ymm2 # ymm2 += A * p

	# s[j..j+3] += A[j..j+3] * r[i]
	vmovupd (%rax), %ymm5       # Reload A
	vmulpd  %ymm3, %ymm5, %ymm5 # ymm5 = A[j..j+3] * r[i]
	vaddpd  %ymm5, (%r13), %ymm5 # ymm5 = s[j..j+3] + A*r[i]
	vmovupd %ymm5, (%r13)       # store back to s[j..j+3]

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
	vextractf128 $1, %ymm2, %xmm1  # xmm1 = [d2, d3]
	vaddpd  %xmm1, %xmm2, %xmm2   # xmm2 (low) = [d0+d2, d1+d3]
	vshufpd $1, %xmm2, %xmm2, %xmm1  # xmm1 = [d1+d3, d1+d3]
	vaddpd  %xmm1, %xmm2, %xmm2   # xmm2 = [total, total]
	# The total is in the low double of xmm2.

	# Scalar part for remaining elements (if m % 4 != 0)
	movq    %r15, %rcx           # rcx = number of elements already processed in vector part
	movq    %rdi, %r14          # r14 = m
	cmpq    %r14, %rcx
	je      .Lscalar_done

.Lscalar_loop:
	movsd   (%rax), %xmm4       # A[j]
	movsd   (%rbx), %xmm5       # p[j]
	vmulsd  %xmm5, %xmm4, %xmm4 # xmm4 = A[j] * p[j]
	vaddsd  %xmm4, %xmm2, %xmm2 # xmm2 (low) += A[j]*p[j]

	# s[j] += A[j] * r[i]
	movsd   (%rax), %xmm4       # A[j]
	vmulsd  %xmm3, %xmm4, %xmm4 # xmm4 = A[j] * r[i] (xmm3 low is r[i])
	vaddsd  %xmm4, (%r13), %xmm4 # xmm4 = s[j] + A[j]*r[i]
	movsd   %xmm4, (%r13)       # store back

	addq    $8, %rax
	addq    $8, %rbx
	addq    $8, %r13
	addq    $1, %rcx
	cmpq    %r14, %rcx
	jl      .Lscalar_loop
.Lscalar_done:

	# Store the dot product result to q[i]
	movsd   %xmm2, (%r8)        # q[i] = sum (low double of xmm2)

	# Advance to next row
	# Advance r10 (r pointer) and r8 (q pointer)
	addq    $8, %r10
	addq    $8, %r8

	# Advance rdx to next row: rdx += 8*m
	# rdi = m. 8*m might overflow? Unlikely for reasonable sizes.
	# We can compute 8*m by shifting.
	movq    %rdi, %rax           # rax = m
	shlq    $3, %rax             # rax = 8*m
	addq    %rax, %rdx           # rdx += 8*m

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
	ret
	.size bicg, .-bicg
