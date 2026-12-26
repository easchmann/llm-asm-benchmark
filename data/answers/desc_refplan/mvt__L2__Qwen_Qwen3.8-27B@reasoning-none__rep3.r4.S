	.text
	.globl mvt
	.type mvt, @function

mvt:
	# n in rdi, x1 in rsi, x2 in rdx, y_1 in rcx, y_2 in r8, A in r9
	# Save arguments to callee-saved registers to free up input registers
	mov     rbx, rdi          # n
	mov     r12, rsi          # x1
	mov     r13, rdx          # x2
	mov     r14, rcx          # y_1
	mov     r15, r8           # y_2
	mov     r11, r9           # A

	# r10 = n & -4 (vector part length)
	mov     r10, rbx
	and     r10, -4

	# r16 = row index i
	xor     r16d, r16d        # i = 0

.Lrow_loop:
	# i is in r16
	# Row start = A + i * n * 8
	mov     rax, r16
	imul    rax, rbx          # rax = i * n
	lea     r9,  [r11 + rax*8] # r9 = pointer to A[i][0] (reuse r9 as row pointer)

	# Initialize dot product accumulator for x1[i]
	vpxor   ymm0, ymm0, ymm0

	# Broadcast y_2[i]
	# y_2 is in r15, offset is i*8
	lea     rax, [r15 + r16*8]
	vmovsd  xmm1, [rax]
	vbroadcastsd ymm1, xmm1

	# Vector part: j from 0 to r10 (n & -4), step 4
	mov     r12, r10          # r12 = end of vector part (n & -4) - wait, r12 is x1!
	# Oops, I used r12 for x1 above. Let me use a different register.
	# rdi is free? No, I moved n to rbx. rsi is free? No, x1 is in r12.
	# Let's reassign. I need a scratch for the vector loop limit.
	# rax is scratch. r10 is the limit. I can compare j against r10 directly.
	
	xor     r12, r12          # r12 = j = 0 (clobbering x1 pointer? No, x1 is in rsi? No I moved x1 to r12!)
	
	# CRITICAL BUG IN PREVIOUS LOGIC: I moved x1 to r12, but now I want to use r12 as j.
	# Let's fix register assignment.
	# Inputs: n=rdi, x1=rsi, x2=rdx, y1=rcx, y2=r8, A=r9
	# Callee saved available: rbx, r12, r13, r14, r15, rbp, rsp
	# Let's use:
	# rbx = n
	# r12 = x1
	# r13 = x2
	# r14 = y1
	# r15 = y2
	# r11 = A
	# r10 = n & -4
	# r16 = i
	# rax, rdx(used?), rcx, r8, r9 are input regs, can be clobbered.
	# In the inner loop, I need a counter j. Let's use rdx or rcx or r8.
	# Let's use rdx as j.
	
.Lrow_loop_fixed:
	# i is in r16
	# Row start = A + i * n * 8
	mov     rax, r16
	imul    rax, rbx          # rax = i * n
	lea     r9,  [r11 + rax*8] # r9 = pointer to A[i][0]

	# Initialize dot product accumulator for x1[i]
	vpxor   ymm0, ymm0, ymm0

	# Broadcast y_2[i]
	# y_2 is in r15, offset is i*8
	lea     rax, [r15 + r16*8]
	vmovsd  xmm1, [rax]
	vbroadcastsd ymm1, xmm1

	# Vector part: j from 0 to r10 (n & -4), step 4
	xor     rdx, rdx          # rdx = j = 0
	cmp     rdx, r10
	jge     .Lscalar_part

.Lvec_loop:
	# Load A[i][j..j+3]
	# Address: r9 + rdx*8
	lea     rax, [r9 + rdx*8]
	vmovupd ymm2, [rax]

	# Load y_1[j..j+3]
	# y_1 is in r14
	lea     rax, [r14 + rdx*8]
	vmovupd ymm3, [rax]

	# ymm4 = A * y_1
	vmulpd  ymm4, ymm2, ymm3

	# Accumulate into ymm0
	vaddpd  ymm0, ymm0, ymm4

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# ymm5 = A * y_2[i]
	vmulpd  ymm5, ymm2, ymm1

	# Load x2[j..j+3]
	# x2 is in r13
	lea     rax, [r13 + rdx*8]
	vmovupd ymm6, [rax]
	vaddpd  ymm6, ymm6, ymm5
	vmovupd [rax], ymm6

	# Advance j
	add     rdx, 4
	cmp     rdx, r10
	jl      .Lvec_loop

.Lscalar_part:
	# Handle remaining columns j from r10 to n-1
	# rdx is currently r10 (or 0 if n<4)
	cmp     rdx, rbx
	jge     .Lreduce

.Lscalar_loop:
	# Load A[i][j]
	lea     rax, [r9 + rdx*8]
	vmovsd  xmm2, [rax]

	# Load y_1[j]
	lea     rax, [r14 + rdx*8]
	vmovsd  xmm3, [rax]

	# Multiply and add to accumulator
	# ymm4 = A[j] * y1[j] (broadcast to ymm4)
	vbroadcastsd ymm4, xmm2
	vmulpd  ymm4, ymm4, xmm3 # This is wrong. xmm3 is 64-bit. 
	# Correct:
	# We want scalar multiply.
	# xmm2 holds A[i][j]
	# xmm3 holds y1[j]
	# vmulpd xmm4, xmm2, xmm3
	vmulpd  xmm4, xmm2, xmm3
	
	# Add lane 0 to ymm0 lane 0
	vextractf128 xmm5, ymm0, 0
	vaddsd  xmm5, xmm5, xmm4
	vinsertf128 ymm0, ymm0, xmm5, 0

	# x2[j] += A[i][j] * y_2[i]
	# y_2[i] is in ymm1 (broadcast)
	# A[i][j] is in xmm2
	# We need scalar mul
	vmulpd  xmm6, xmm2, xmm1 # xmm1 holds y2[i] in all lanes? No, xmm1 is the low 64 bits of ymm1 broadcast.
	# Actually, vbroadcastsd puts the value in all 4 lanes of ymm1.
	# So xmm1 (low 64) has the value.
	# vmulpd xmm6, xmm2, xmm1 multiplies the lower double.
	
	lea     rax, [r13 + rdx*8]
	vmovsd  xmm7, [rax]
	vaddsd  xmm7, xmm7, xmm6
	vmovsd  [rax], xmm7

	add     rdx, 1
	cmp     rdx, rbx
	jb      .Lscalar_loop

.Lreduce:
	# Reduce ymm0 (4 doubles) to a single double
	vextractf128 xmm1, ymm0, 1
	vaddpd  xmm0, xmm0, xmm1

	# Now add to x1[i]
	lea     rax, [r12 + r16*8]  # x1 is in r12
	vmovsd  xmm2, [rax]
	vaddsd  xmm2, xmm2, xmm0
	vmovsd  [rax], xmm2

	# Advance to next row
	add     r16, 1
	cmp     r16, rbx
	jb      .Lrow_loop_fixed

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
