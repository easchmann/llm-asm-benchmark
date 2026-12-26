	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = [rsp]

	# Save what we need
	mov r10, QWORD PTR [rsp]   # r10 = r
	mov r12, rsi               # r12 = n (row count)
	mov r13, r9                # r13 = p
	mov r14, rcx               # r14 = s

	# r11 = m & ~7 (multiple of 8 for vector part)
	mov r11, rdi
	and r11, -8

	# Clear s[0..m-1]
	vpxor ymm0, ymm0, ymm0

	# Vector clear: 8 doubles at a time
	mov rax, r11
	shr rax, 3                 # number of 8-element groups
	mov r15, r14               # r15 = s pointer
	jmp clear_s_vec_done:
clear_s_vec:
	movdqu YMMWORD PTR [r15], ymm0
	add r15, 64
	dec rax
	jnz clear_s_vec
clear_s_vec_done:

	# Scalar tail clear
	mov rax, rdi
	and rax, 7
	jmp clear_s_tail_done:
clear_s_tail:
	movsd QWORD PTR [r15], xmm0
	add r15, 8
	dec rax
	jnz clear_s_tail
clear_s_tail_done:

	# Main row loop
	jmp row_loop_done:
row_loop:
	# rdx = pointer to current row of A
	# r10 = pointer to r[i]
	# r8 = pointer to q[i]
	# r14 = s base, r13 = p base

	# Clear dot product accumulator
	vpxor ymm2, ymm2, ymm2

	# Load r[i] and broadcast
	movsd xmm0, [r10]
	vbroadcastsd ymm3, xmm0

	# Vector part: process 8 elements at a time
	mov rax, r11
	shr rax, 3                 # number of groups
	mov r15, r14               # s pointer (current row offset)
	mov r16, r13               # p pointer
	mov r17, rdx               # A row pointer
	jmp row_vec_done:
row_vec:
	# Load A[i][j..j+7]
	movdqu ymm4, [r17]
	# Load p[j..j+7]
	movdqu ymm5, [r16]
	# ymm2 += A * p
	vmulpd ymm5, ymm4, ymm5
	vaddpd ymm2, ymm2, ymm5

	# s[j..j+7] += A * r[i]
	vmulpd ymm4, ymm4, ymm3
	movdqu ymm5, [r15]
	vaddpd ymm5, ymm5, ymm4
	movdqu [r15], ymm5

	add r17, 64
	add r16, 64
	add r15, 64
	dec rax
	jnz row_vec
row_vec_done:

	# Scalar tail
	mov rax, rdi
	and rax, 7
	# Initialize scalar accumulator for dot product
	# We'll reduce ymm2 after the scalar loop
	vxorpd xmm6, xmm6, xmm6
	jmp row_tail_done:
row_tail:
	# Load A[i][j]
	movsd xmm4, [r17]
	# Load p[j]
	movsd xmm5, [r16]
	mulsd xmm5, xmm4
	addsd xmm6, xmm5

	# s[j] += A[i][j] * r[i]
	movsd xmm4, [r17]
	mulsd xmm4, xmm0
	movsd xmm5, [r15]
	addsd xmm5, xmm4
	movsd [r15], xmm5

	add r17, 8
	add r16, 8
	add r15, 8
	dec rax
	jnz row_tail
row_tail_done:

	# Reduce ymm2 to scalar
	# ymm2 = [d0..d7]
	# Sum all 8 doubles
	# Horizontal add
	# xmm0 = high 128 bits of ymm2 = d4,d5,d6,d7
	movhpd xmm1, ymm2
	vaddpd xmm1, ymm2, xmm1  # xmm1 = [d0+d4, d1+d5, d2+d6, d3+d7]
	# Now xmm1 has 4 doubles, we need to sum them
	# xmm1 = [e0, e1, e2, e3]
	# Move high 64 bits
	# Let's do: h = upper 64 bits of xmm1
	# Actually, let's use a different approach
	# Shuffle to get pairs
	movhps xmm1, ymm2  # This is for 128-bit... let me use a cleaner reduction

	# Standard horizontal sum for 256-bit:
	# ymm2 = [a, b, c, d, e, f, g, h]
	# Step 1: [a+e, b+f, c+g, d+h] in low 128, and [a+e, b+f, c+g, d+h] in high 128 (after shuffling)
	# Actually, let's just do it step by step with 128-bit ops.

	# Let me use a simpler approach: convert to 4 doubles in a 128-bit register
	# ymm2 low 128 = [a,b,c,d], high 128 = [e,f,g,h]
	movhpd xmm1, ymm2  # xmm1 = [e, f, g, h]? No, movhpd for 256-bit source:
	# movhpd xmm1, ymm2 -> xmm1 = high 128 bits of ymm2 = [e, f, g, h] where ymm2=[a,b,c,d,e,f,g,h]
	# Wait, I need to be careful. For 256-bit to 128-bit:
	# The destination gets the upper 128 bits.
	# ymm2 bits 0-127 = [a,b,c,d] (8 doubles total, so a is double 0, ..., d is double 3)
	# ymm2 bits 128-255 = [e,f,g,h] (doubles 4-7)
	# movhpd xmm1, ymm2 -> xmm1 = bits 128-255 = [e,f,g,h]

	vaddpd xmm1, ymm2, xmm1  # xmm1 = [a+e, b+f, c+g, d+h]

	# Now sum the 4 doubles in xmm1
	# xmm1 = [p, q, r, s]
	# We need p+q+r+s
	# Move high 64 bits to a temp
	movhpd xmm2, xmm1  # xmm2 = [r, s, ?, ?] -- no, movhpd for 128-bit source:
	# xmm1 is 128-bit = [p,q,r,s] (4 doubles)
	# movhpd xmm2, xmm1 -> xmm2 = high 64 bits = [s, ?, ?, ?] -- this only gives one double
	# This is getting messy. Let me use a different reduction.

	# Let's just do pairwise additions:
	# xmm1 = [a+e, b+f, c+g, d+h] = [u, v, w, x]
	# u+v and w+x
	# Shuffle: [u, v, w, x] -> [u, v, u, v] and [w, x, w, x]? 
	# Simpler: just add elements directly.

	# Let me use a cleaner method:
	# After vaddpd xmm1, ymm2, xmm1, xmm1 = [u,v,w,x]
	# Extract high 64: use movhlps or similar
	# For 128-bit XMM:
	# [u, v, w, x] where u is lowest 64 bits
	# movhlps xmm2, xmm1 -> xmm2 = [w, x, w, x] (high 64 bits duplicated? No)
	# movhlps copies bytes 8-15 to bytes 0-7.
	# So if xmm1 = [u(0-7), v(8-15), w(16-23), x(24-31)] in bytes:
	# movhlps xmm2, xmm1 -> xmm2 = [w(8-15 from source), x(16-23 from source), ...]
	# Hmm, this is byte-level.

	# Let me just do it the brute force way with scalar adds:
	# Reduce ymm2 by extracting each double and summing.
	# Or better: use a standard horizontal sum.

	# Standard AVX horizontal sum for 8 doubles:
	# ymm2 = [d0, d1, d2, d3, d4, d5, d6, d7]
	# 1. [d0+d4, d1+d5, d2+d6, d3+d7, ?, ?, ?, ?]
	#    xmm_tmp = high 128 bits of ymm2
	#    movhpd xmm0, ymm2  # xmm0 = [d4,d5,d6,d7]
	#    vaddpd xmm0, ymm2, xmm0  # xmm0 = [d0+d4, d1+d5, d2+d6, d3+d7]
	# 2. Now xmm0 = [e0, e1, e2, e3]
	#    Shuffle to get [e0+e2, e1+e3, ?, ?]
	#    movhlps xmm1, xmm0  # xmm1 = [e2, e3, e2, e3]? 
	#    Actually for 128-bit: xmm0 = [e0, e1, e2, e3] (each 64 bits)
	#    movhlps xmm1, xmm0 -> xmm1 = [e2, e3, e2, e3] (copies bytes 8-15 to 0-7)
	#    vaddpd xmm1, xmm0, xmm1 -> xmm1 = [e0+e2, e1+e3, ?, ?]
	# 3. Now sum the first two: e0+e2 and e1+e3
	#    movhpd xmm2, xmm1  # xmm2 = [e1+e3, ?, ?, ?]
	#    addsd xmm1, xmm2 -> xmm1 low = (e0+e2) + (e1+e3)

	# Let me just implement this:
	movhpd xmm1, ymm2
	vaddpd xmm1, ymm2, xmm1
	# xmm1 = [e0, e1, e2, e3] where e0=d0+d4, e1=d1+d5, e2=d2+d6, e3=d3+d7
	movhlps xmm2, xmm1
	vaddpd xmm2, xmm1, xmm2
	# xmm2 low 64 bits = e0+e2, next 64 bits = e1+e3
	movhpd xmm3, xmm2
	addsd xmm2, xmm3
	# xmm2 low 64 bits = (e0+e2)+(e1+e3) = sum of all 8

	# Add the scalar tail accumulation
	addsd xmm2, xmm6

	# Store to q[i]
	movsd [r8], xmm2

	# Advance pointers
	leaq rdx, [rdx + rdi*8]  # rdx += m*8
	add r10, 8
	add r8, 8
	dec r12
row_loop_done:
	cmp r12, 0
	jg row_loop

	vzeroupper
	ret
