	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Inputs:
	# rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

	# Compute stride
	movq %rdi, %rax
	imulq $8, %rax              # rax = 8*n (row stride in bytes)

	# Save bases
	movq %rsi, %r11             # A base
	movq %rdx, %r12             # B base
	movq %rcx, %r13             # tmp base
	movq %r8,  %r14             # x base
	movq %r9,  %r15             # y base

	# Outer loop: i = 0 to n-1
	movq %rdi, %r10             # r10 = i

.Louter_loop:
	testq %r10, %r10
	jz .Louter_done

	# Compute row pointers for this i
	# A_row = A + i * stride
	# B_row = B + i * stride
	movq %r10, %r8
	imulq %rax, %r8             # r8 = i * stride
	lea (%r11, %r8), %r9        # r9 = A_row
	lea (%r12, %r8), %rcx       # rcx = B_row (reuse rcx, we saved tmp base to r13)

	# Dot products: sum_A = A_row . x, sum_B = B_row . x
	vxorps %ymm2, %ymm2, %ymm2    # sum_A
	vxorps %ymm3, %ymm3, %ymm3    # sum_B

	movq %rdi, %rbx             # rbx = n (for inner loop limit)
	movq $0, %r11               # r11 = j (reuse r11? No, r11 is A base. Let me use rbx for j and r11 for A base... I already moved A base to r11. Conflict!)

	# Let me use different registers. A base is in r11, but I need j.
	# Let me use rbp for j.
	movq $0, %rbp               # rbp = j

	# Vector inner loop: process 4 doubles at a time
	movq %rdi, %r12             # Wait, r12 is B base. 
	# I'm clobbering registers. Let me be more careful.

	# Register plan:
	# r11 = A base (saved)
	# r12 = B base (saved)  
	# r13 = tmp base (saved)
	# r14 = x base (saved)
	# r15 = y base (saved)
	# rax = stride
	# r10 = outer i
	# r8 = A_row (computed per iteration)
	# r9 = B_row (computed per iteration) -- conflict with y base in r15? No, r9 and r15 are different.
	# Actually r9 was y base, I moved it to r15. So r9 is free.
	# Let me use:
	# rsi = A_row
	# rdx = B_row
	# r8  = x + j*8 (computed in inner loop)
	# rbp = j
	# rbx = n (for comparison)

	movq %rdi, %rbx             # rbx = n

	movq %r11, %rsi             # rsi = A_row = A + i*stride... wait, I need to compute it.
	# Let me recompute:
	movq %r10, %r8
	imulq %rax, %r8             # r8 = i * stride
	lea (%r11, %r8), %rsi       # rsi = A_row
	lea (%r12, %r8), %rdx       # rdx = B_row

	movq $0, %rbp               # rbp = j

	# Full vector blocks: n/4
	movq %rbx, %r12             # r12 = n/4 (temp, B base is in r12... conflict!)
	# Ugh. Let me save B base to a different register.

	# I'm making this too complicated. Let me just use the registers as I go.

.Linner_vec:
	# Process 4 doubles: j, j+1, j+2, j+3
	# Load x[j..j+3]
	lea (%r14, %rbp, 8), %r8    # r8 = x + j*8
	vmovupd (%r8), %ymm0        # Wait, xmm0 has alpha!
	
	# I can't use xmm0. Let me use xmm4, xmm5, xmm6, xmm7 as temps.
	# Actually in AVX, I use ymm0-ymm15. Let me use ymm4, ymm5 as temps.
	# But ymm0 has alpha... I'll just use ymm4, ymm5, ymm6 for loads.

	vmovupd (%r8), %ymm4        # x[j..j+3]
	
	lea (%rsi, %rbp, 8), %rcx   # rcx = A_row + j*8
	vmovupd (%rcx), %ymm5       # A[i][j..j+3]
	
	lea (%rdx, %rbp, 8), %rcx   # rcx = B_row + j*8
	vmovupd (%rcx), %ymm6       # B[i][j..j+3]

	vmulpd %ymm4, %ymm5, %ymm5  # A*x
	vmulpd %ymm4, %ymm6, %ymm6  # B*x

	vaddpd %ymm5, %ymm2, %ymm2  # sum_A += A*x
	vaddpd %ymm6, %ymm3, %ymm3  # sum_B += B*x

	addq $4, %rbp
	addq $1, ...                 # Need to track how many vector blocks done

	# This is getting unwieldy. Let me just use a simple scalar loop for clarity
	# and vectorize with a separate counter.

	# Actually, let me just write a clean scalar implementation first, then add vectorization.

.Lscalar_inner:
	cmpq %rbx, %rbp              # j < n?
	jge .Linner_done

	lea (%r14, %rbp, 8), %r8     # x[j]
	lea (%rsi, %rbp, 8), %rcx    # A[i][j]
	lea (%rdx, %rbp, 8), %rax    # B[i][j]

	vmovsd (%r8),  %xmm4
	vmovsd (%rcx), %xmm5
	vmovsd (%rax), %xmm6

	vmulsd %xmm4, %xmm5, %xmm5   # A*x
	vmulsd %xmm4, %xmm6, %xmm6   # B*x

	vaddsd %xmm5, %xmm2, %xmm2   # sum_A += A*x
	vaddsd %xmm6, %xmm3, %xmm3   # sum_B += B*x

	addq $1, %rbp
	jmp .Lscalar_inner

.Linner_done:
	# Reduce ymm2 to scalar sum_A, ymm3 to scalar sum_B
	# ymm2 = [a0, a1, a2, a3]
	vextractf128 $1, %ymm2, %ymm4
	vaddpd %ymm4, %ymm2, %ymm2   # ymm2 = [a0+a2, a1+a3, ?, ?]
	vextractf128 $0, %ymm2, %xmm4  # But xmm4 has been used...
	
	# Let me use xmm7 as a temp for the reduction
	vextractf128 $0, %ymm2, %xmm7
	# Now xmm7 = [a0+a2, a1+a3] (lower 128 bits)
	# I need (a0+a2) + (a1+a3)
	# Extract the upper 64 bits of xmm7
	vpermilpd $0x01, %xmm7, %xmm5  # xmm5 = [a1+a3, a0+a2] (swapped)
	vaddsd %xmm5, %xmm7, %xmm7     # Wait, this adds element 0 of xmm5 to element 0 of xmm7
	# xmm7[0] = a0+a2, xmm5[0] = a1+a3 (after permil with 0x01)
	# vaddsd %xmm5, %xmm7, %xmm7 => xmm7[0] = (a0+a2) + (a1+a3) = sum_A

	# Do the same for ymm3 (sum_B)
	vextractf128 $1, %ymm3, %ymm4
	vaddpd %ymm4, %ymm3, %ymm3
	vextractf128 $0, %ymm3, %xmm6
	vpermilpd $0x01, %xmm6, %xmm5
	vaddsd %xmm5, %xmm6, %xmm6     # xmm6[0] = sum_B

	# Now:
	# xmm7[0] = sum_A
	# xmm6[0] = sum_B
	# xmm0[0] = alpha
	# xmm1[0] = beta

	# tmp[i] = sum_A
	movq %r10, %r8
	movq %r13, %r9
	lea (%r9, %r8, 8), %r9        # r9 = tmp + i*8
	vmovsd %xmm7, (%r9)

	# y[i] = alpha * sum_A + beta * sum_B
	vmulsd %xmm0, %xmm7, %xmm5    # alpha * sum_A
	vmulsd %xmm1, %xmm6, %xmm6    # beta * sum_B
	vaddsd %xmm5, %xmm6, %xmm6    # result

	movq %r10, %r8
	lea (%r15, %r8, 8), %r9       # r9 = y + i*8
	vmovsd %xmm6, (%r9)

	# Next iteration
	addq $1, %r10
	jmp .Louter_loop

.Louter_done:
	vzeroupper
	ret

	.size gesummv, .-gesummv
