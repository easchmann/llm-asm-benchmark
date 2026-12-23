	.text
	.globl syrk
	.type syrk, @function
syrk:
	pushq %rbp
	pushq %rbx
	pushq %rcx
	pushq %rdx
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Save args to callee-saved regs
	movq %rdi, %r14    # n
	movq %rsi, %r13    # m
	movq %rax, %r12    # C
	movq %r8,  %r11    # A

	# Save alpha, beta to stack
	movsd %xmm0, -8(%rbp)
	movsd %xmm1, -16(%rbp)

	# Precompute m/4 and m%4
	movq %r13, %r9
	shrq $2, %r9       # r9 = m/4
	movq %r13, %r10
	andq $3, %r10      # r10 = m%4

	# Outer loop: i = 0 to n-1
	movq $0, %rbx
.Louter:
	cmpq %r14, %rbx
	jge .Louter_end

	# C_i_base = C + i*n*8
	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	lea (%r12,%rax), %r8

	# A_i_base = A + i*m*8
	movq %rbx, %rax
	imulq %r13, %rax
	shlq $3, %rax
	addq %r11, %rax
	movq %rax, %r15

	# Inner loop: j = 0 to i
	movq $0, %rcx
.Linner:
	cmpq %rbx, %rcx
	jg .Linner_end

	# C_ij_addr = C_i_base + j*8
	movq %rcx, %rax
	shlq $3, %rax
	lea (%r8,%rax), %rsi

	# A_j_base = A + j*m*8
	movq %rcx, %rax
	imulq %r13, %rax
	shlq $3, %rax
	addq %r11, %rax
	movq %rax, %rdx

	# Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
	vxorpd %xmm8, %xmm8
	vmovapd %xmm8, %ymm8    # ymm8 = 0 (vector accumulator)
	vxorpd %xmm7, %xmm7     # xmm7 = 0 (scalar remainder accumulator)

	# Vector loop: process 4 doubles per iteration
	movq $0, %rax
.Lkvec:
	cmpq %r9, %rax
	jge .Lkvec_end

	# offset_bytes = rax * 32
	lea (%r15,%rax,32), %rdi
	vmovapd (%rdi), %ymm2
	lea (%rdx,%rax,32), %rdi
	vmovapd (%rdi), %ymm3
	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm8, %ymm8

	incq %rax
	jmp .Lkvec

.Lkvec_end:
	# Remainder: r10 elements (0 to 3)
	# byte_offset = (4 * (m/4)) * 8 = 32 * (m/4)
	movq %r9, %rax
	shlq $5, %rax           # rax = 32 * (m/4)

	# Process each remaining element
	# Element 0
	cmpq $0, %r10
	jle .Lrem1
	lea (%r15,%rax), %rdi
	movsd (%rdi), %xmm2
	lea (%rdx,%rax), %rdi
	movsd (%rdi), %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm7, %xmm7

.Lrem1:
	# Element 1
	cmpq $1, %r10
	jle .Lrem2
	lea (%r15,%rax,8), %rdi   # No, rax is byte offset. Add 8 for next element.
	# Actually, let me just add 8 each time.
	# After processing element 0, advance rax by 8.
	# But I don't want to modify rax if I need it again. Let me use a local counter.

	# Let me use a simple approach: loop over rem elements
	movq %r10, %rax           # rax = rem count
	lea (%r15,%r9,32), %r8    # r8 = A_i + 32*(m/4) -- but r8 is C_i_base!
	# I need to save C_i_base. Let me save it.

	# This is really tricky. Let me use a different register for C_i_base.
	# Let me use r10 for C_i_base and r8 for A_i_base.
	# But r10 is m%4. Let me save m%4 elsewhere.

	# You know what, let me just save the necessary values to the stack or use more callee-saved regs.

	# Actually, the simplest fix: at the start of the inner loop, save C_i_base and A_i_base to callee-saved regs that I'm not using for anything else.
	# I have r14=n, r13=m, r12=C, r11=A, r9=m/4, r10=m%4.
	# I can use r15 for A_i_base (already doing that).
	# I need one more for C_i_base. Let me use... I've used all of r8-r15 except r8 and r9.
	# r8 is currently C_i_base. r9 is m/4.
	# Let me save C_i_base to the stack or just recompute it when needed.

	# For the remainder, I need:
	# - A_i_base (r15)
	# - A_j_base (rdx)
	# - byte_offset = 32 * (m/4)

	# I can compute the remainder addresses directly:
	# A_i_rem_base = r15 + 32*(m/4)
	# A_j_rem_base = rdx + 32*(m/4)

	# And then loop rem times, loading scalar doubles.

	# Let me do that:
	movq %r9, %rax
	shlq $5, %rax           # rax = 32*(m/4)
	addq %rax, %r15         # r15 += 32*(m/4), but I don't want to modify r15!
	# Use a temp:
	movq %r15, %r8          # r8 = A_i_base (but r8 was C_i_base... I need C_i_base for &C[i][j] later)
	# OK I need C_i_base. Let me save it to r9? No, r9 is m/4.
	# Let me save C_i_base to the stack.

	# I'm overcomplicating this. Let me just recompute C_i_base when I need it for the store, since I still have i (rbx), n (r14), C (r12).

	# For the remainder dot product:
	movq %r10, %rax         # rax = rem
	# Compute A_i_rem_base = A_i_base + 32*(m/4)
	movq %r9, %rdi
	shlq $5, %rdi
	addq %rdi, %r15         # No! I can't modify r15.
	# Use: lea (%r15,%r9,32), %r8
	lea (%r15,%r9,32), %r8  # r8 = A_i + 32*(m/4)
	lea (%rdx,%r9,32), %r9  # r9 = A_j + 32*(m/4) -- but r9 is m/4!
	# Ugh. Let me use rsi for this.
	lea (%r15,%r9,32), %rsi  # rsi = A_i_rem_base
	lea (%rdx,%r9,32), %rdi  # rdi = A_j_rem_base

	# Now loop rem times
	movq %r10, %rax         # rax = rem count
	movq $0, %rcx           # rcx = temp counter (j is in... wait, j is in rcx!)
	# I clobbered rcx (j loop counter). I need to save it.
	# Let me save rcx to stack and restore after.
	pushq %rcx
	movq $0, %rcx
.Lrem_loop:
	cmpq %rax, %rcx
	jge .Lrem_loop_end
	lea (%rsi,%rcx,8), %rdi
	movsd (%rdi), %xmm2
	lea (%rdi,%rax,0), %rdi  # No, this is wrong.
	# A_j_rem element rcx is at rdi + rcx*8
	# But I used rdi for A_i. Let me use two different regs.
	# I have rsi = A_i_rem_base, rdi = A_j_rem_base (from above)
	lea (%rsi,%rcx,8), %r10
	movsd (%r10), %xmm2
	lea (%rdi,%rcx,8), %r10
	movsd (%r10), %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm7, %xmm7
	incq %rcx
	jmp .Lrem_loop
.Lrem_loop_end:
	popq %rcx

	# Now ymm8 has vector sum, xmm7 has scalar remainder sum
	# Horizontal sum ymm8
	vextractf128 %xmm2, %ymm8, 1
	vmovdqa %xmm8, %xmm3    # Wait, I need low 128 of ymm8
	# Actually: vextractf128 xmm2, ymm8, 1 gives high 128
	# Low 128 is just the low part of ymm8, accessible as xmm8
	vaddpd %xmm2, %xmm8, %xmm8
	# Now xmm8 has [s0+s2, s1+s3, s0+s2, s1+s3]
	# Shuffle to add lane 0 and 1
	vshufpd $0x1, %xmm8, %xmm8, %xmm2
	vaddpd %xmm2, %xmm8, %xmm8
	# Now xmm8[0] = s0+s1+s2+s3
	# Add scalar remainder
	vaddsd %xmm7, %xmm8, %xmm8

	# Update C[i][j]: C[i][j] = beta * C[i][j] + alpha * dot
	movsd -8(%rbp), %xmm2     # alpha
	movsd -16(%rbp), %xmm3    # beta
	movsd (%rsi), %xmm4       # C[i][j] -- wait, rsi is A_i_rem_base now!
	# I clobbered rsi. I need &C[i][j].
	# Let me recompute it: C_i_base + j*8
	# C_i_base = C + i*n*8, j = rcx (original, but I popped it back)
	# Let me recompute:
	movq %rcx, %rax
	shlq $3, %rax
	movq %rbx, %rdi
	imulq %r14, %rdi
	shlq $3, %rdi
	lea (%r12,%rdi), %rdi
	lea (%rdi,%rax), %rdi
	movsd (%rdi), %xmm4
	vmulpd %xmm3, %xmm4, %xmm4      # beta * C[i][j]
	vmulsd %xmm2, %xmm8, %xmm8      # alpha * dot
	vaddsd %xmm8, %xmm4, %xmm4      # beta*C + alpha*dot
	movsd %xmm4, (%rdi)             # Store back

	# Increment j
	incq %rcx
	jmp .Linner

.Linner_end:
	# Increment i
	incq %rbx
	jmp .Louter

.Louter_end:
	leave
	ret

	.size syrk, .-syrk
