	.text
	.globl mvt
	.type mvt, @function

mvt:
	# System V x86-64 calling convention:
	#   rdi = n
	#   rsi = x1 (double *)
	#   rdx = x2 (double *)
	#   rcx = y_1 (const double *)
	#   r8  = y_2 (const double *)
	#   r9  = A (const double *)

	# Preserve arguments in callee-saved / available registers
	mov     rbx, rdi          # n
	mov     r12, rsi          # x1
	mov     r13, rdx          # x2
	mov     r14, rcx          # y_1
	mov     r15, r8           # y_2
	mov     r11, r9           # A

	# r10 = n & -4 (number of elements in vector part)
	mov     r10, rbx
	and     r10, $-4

	# r16 = row index i, start at 0
	xor     r16d, r16d

.Lrow_loop:
	# r16 = i
	# Compute row pointer: A + i * n * 8
	mov     rax, r16
	imul    rax, rbx          # rax = i * n
	shl     rax, 3            # rax = i * n * 8
	lea     r9, [r11 + rax]   # r9 = &A[i][0]

	# Clear dot-product accumulator for x1[i]
	vpxor   ymm0, ymm0, ymm0

	# Broadcast y_2[i]
	lea     rax, [r15 + r16*8]
	vmovsd  xmm1, [rax]
	vbroadcastsd ymm1, xmm1

	# Vector part: j from 0 to r10 step 4
	xor     r13d, r13d        # r13 = j (offset in elements) -- wait, r13 is x2!
	# Oops, r13 holds x2. Let me use a different register for j.
	# Let's use rax for j offset in the inner loop, but we need rax for addresses.
	# Actually, let's just use rdx as a temporary counter for j.
	# But rdx is clobberable. That's fine.

	xor     rdx, rdx          # rdx = j (in elements, 0, 4, 8, ...)

.Lvec_loop:
	cmp     rdx, r10
	je      .Lscalar_part

	# Load A[i][j..j+3]
	# Address: r9 + rdx*8
	lea     rax, [r9 + rdx*8]
	vmovupd ymm2, [rax]

	# Load y_1[j..j+3]
	# Address: r14 + rdx*8
	lea     rax, [r14 + rdx*8]
	vmovupd ymm3, [rax]

	# ymm4 = A[i][j..j+3] * y_1[j..j+3]
	vmulpd  ymm4, ymm2, ymm3

	# Accumulate dot product
	vaddpd  ymm0, ymm0, ymm4

	# ymm5 = A[i][j..j+3] * y_2[i]
	vmulpd  ymm5, ymm2, ymm1

	# x2[j..j+3] += ymm5
	# Address: r13 + rdx*8
	lea     rax, [r13 + rdx*8]
	vmovupd ymm6, [rax]
	vaddpd  ymm6, ymm6, ymm5
	vmovupd [rax], ymm6

	# Advance j
	add     rdx, 4
	jmp     .Lvec_loop

.Lscalar_part:
	# Handle remaining columns from r10 to n-1
	# rdx currently holds r10 (or 0 if n<4)
	cmp     rdx, rbx
	je      .Lreduce

.Lscalar_loop:
	# j is in rdx
	# Load A[i][j]
	lea     rax, [r9 + rdx*8]
	vmovsd  xmm2, [rax]

	# Load y_1[j]
	lea     rax, [r14 + rdx*8]
	vmovsd  xmm3, [rax]

	# Multiply A[i][j] * y_1[j]
	vmulpd  xmm4, xmm2, xmm3

	# Add to lane 0 of ymm0
	vextractf128 xmm5, ymm0, 0
	vaddpd  xmm5, xmm5, xmm4
	vinsertf128 ymm0, ymm0, xmm5, 0

	# x2[j] += A[i][j] * y_2[i]
	# y_2[i] is in xmm1 (low 64 bits of broadcast ymm1)
	vmulpd  xmm6, xmm2, xmm1

	# Load x2[j]
	lea     rax, [r13 + rdx*8]
	vmovsd  xmm7, [rax]
	vaddpd  xmm7, xmm7, xmm6
	vmovsd  [rax], xmm7

	# Advance j
	add     rdx, 1
	cmp     rdx, rbx
	jne     .Lscalar_loop

.Lreduce:
	# Reduce ymm0 to a scalar in xmm0
	vextractf128 xmm1, ymm0, 1
	vaddpd  xmm0, xmm0, xmm1

	# x1[i] += sum
	lea     rax, [r12 + r16*8]
	vmovsd  xmm2, [rax]
	vaddsd  xmm2, xmm2, xmm0
	vmovsd  [rax], xmm2

	# Advance to next row
	add     r16, 1
	cmp     r16, rbx
	jne     .Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
