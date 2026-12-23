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
	
	# No need for a frame pointer, so just adjust stack if needed
	# Actually, we don't modify %rsp in a way that requires alignment beyond the call.
	# The 7th argument is at 8(%rsp) on entry.
	
	movq    8(%rsp), %r10       # r10 = r (pointer to vector r)
	
	# rdi = m, rsi = n
	# rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
	
	# Step 1: Clear s (m doubles)
	# We will zero s using a simple loop. Since s is output-only, we must initialize it.
	movq    %rcx, %rax          # rax = pointer to s
	movq    %rdi, %rcx          # rcx = m (counter)
	pxor    %xmm0, %xmm0        # xmm0 = 0.0 (double zero)
	
	# Vector part: clear 4 at a time
	movq    %rdi, %rdx
	andq    $-4, %rdx           # rdx = m & ~3 (number of elements in vector part)
	jmp     .Lclear_vec_check
.Lclear_vec_loop:
	vmovapd %ymm0, (%rax)       # ymm0 is also zero from pxor (only low 128 was set, but pxor clears all? No, pxor is 128-bit).
	# Actually, pxor %xmm0, %xmm0 only clears xmm0. To clear ymm0, we should use vpxor or vmovapd with zeroed ymm.
	# Let's use a different approach for zeroing ymm0.
	vxorpd  %ymm0, %ymm0        # Clear ymm0
.Lclear_vec_loop2:
	vmovapd %ymm0, (%rax)
	addq    $32, %rax
	subq    $4, %rdx
	testq   %rdx, %rdx
	jg      .Lclear_vec_loop2
.Lclear_vec_check:
	
	# Scalar tail for clearing
	movq    %rdi, %rcx          # rcx = m
	movq    %rcx, %rax          # Wait, rax is already advanced. Let's recalculate the tail pointer.
	# The tail starts at s + (m & ~3) * 8
	movq    %rdi, %r11
	andq    $-4, %r11           # r11 = m & ~3
	# rax was advanced by 32 * (m&~3)/4 = 8 * (m&~3). So rax is at the tail.
	# But wait, if m&~3 is 0, the vector loop didn't run, rax is at s.
	# If m&~3 > 0, rax is at s + 8*(m&~3).
	# So rax points to the start of the scalar tail.
	
	movq    %rdi, %rcx          # rcx = m
	subq    %r11, %rcx          # rcx = m - (m&~3) = m % 4 (number of scalar elements)
.Lclear_scalar_loop:
	testq   %rcx, %rcx
	jle     .Lclear_done
	movsd   %xmm0, (%rax)       # xmm0 is zero
	addq    $8, %rax
	decq    %rcx
	jmp     .Lclear_scalar_loop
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
	movq    %r9, %rbx           # rbx = p pointer
	movq    %rcx, %r13          # r13 = s pointer (base of s, since s is not advanced across rows? Wait, s is accumulated, so we need to point to the correct offset in s)
	# Actually, s is a vector of length m. For each row, we add A[i][j]*r[i] to s[j].
	# So for row i, we add to s[0..m-1]. The pointer to s is always rcx (the base).
	# But in the vector loop, we need to process s[0..m-1] for each row.
	# So r13 should be the base of s, and we advance it within the vector loop, then reset for the next row? No, we process the whole vector for each row.
	# So for each row, we start at s[0] again.
	movq    %rcx, %r13          # r13 = base of s
	movq    %rdi, %r14          # r14 = m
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
	vmovupd (%rax), %ymm5       # Reload A (since ymm4 was overwritten, but we can reuse ymm4 if careful. Let's reload to be safe)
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
	addpd   %xmm1, %xmm2          # xmm2 (low) = [d0+d2, d1+d3]
	movhlps %xmm2, %xmm1          # xmm1 = [d1+d3, d1+d3]
	addpd   %xmm1, %xmm2          # xmm2 = [total, total]
	# The total is in the low double of xmm2.
	
	# Scalar part for remaining elements (if m % 4 != 0)
	movq    %r15, %rcx           # rcx = number of elements already processed in vector part
	movq    %rdi, %r14          # r14 = m
	cmpq    %r14, %rcx
	je      .Lscalar_done
	
.Lscalar_loop:
	movsd   (%rax), %xmm4       # A[j]
	movsd   (%rbx), %xmm5       # p[j]
	mulsd   %xmm5, %xmm4        # xmm4 = A[j] * p[j]
	addsd   %xmm4, %xmm2        # xmm2 (low) += A[j]*p[j]
	
	# s[j] += A[j] * r[i]
	movsd   (%rax), %xmm4       # A[j]
	mulsd   %xmm3, %xmm4        # xmm4 = A[j] * r[i] (xmm3 low is r[i])
	addsd   %xmm4, (%r13)       # s[j] += A[j]*r[i]
	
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
	# We need the value of m. It's in rdi.
	# rdx = current row start. Next row = rdx + 8*m
	# But rdi is m. 8*m might overflow? Unlikely for reasonable sizes.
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
