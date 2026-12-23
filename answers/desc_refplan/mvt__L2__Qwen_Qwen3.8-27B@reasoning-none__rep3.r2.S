	.text
	.globl mvt
	.type mvt, @function

mvt:
	# n in rdi, x1 in rsi, x2 in rdx, y_1 in rcx, y_2 in r8, A in r9
	mov     rax, rdi          # rax = n
	test    rax, rax
	jle     .Ldone            # n >= 1 per spec, but guard anyway
	and     rax, -4
	mov     r10, rax          # r10 = n & -4 (vector part length)

	# r11 = row index i
	xor     r11d, r11d        # i = 0

.Lrow_loop:
	# i is in r11
	# Row start = A + i * n * 8
	mov     rax, r11
	imul    rax, rdi          # rax = i * n
	lea     r12, [r9 + rax*8] # r12 = pointer to A[i][0]

	# Initialize dot product accumulator for x1[i]
	vpxor   ymm0, ymm0

	# Broadcast y_2[i]
	# y_2 is in r8, offset is i*8
	lea     rax, [r8 + r11*8]
	vmovsd  xmm1, QWORD PTR [rax]
	vbroadcastsd ymm1, xmm1

	# Vector part: j from 0 to r10 (n&-4), step 4
	mov     r14, r10          # r14 = end of vector part (n & -4)
	xor     r13, r13          # r13 = j = 0
	cmp     r13, r14
	jge     .Lscalar_part

.Lvec_loop:
	# Load A[i][j..j+3]
	# Address: r12 + r13*8
	lea     rax, [r12 + r13*8]
	vmovupd ymm2, YMMWORD PTR [rax]

	# Load y_1[j..j+3]
	# y_1 is in rcx
	lea     rax, [rcx + r13*8]
	vmovupd ymm3, YMMWORD PTR [rax]

	# ymm4 = A * y_1
	vmulpd  ymm4, ymm2, ymm3

	# Accumulate into ymm0
	vaddpd  ymm0, ymm0, ymm4

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# ymm5 = A * y_2[i]
	vmulpd  ymm5, ymm2, ymm1

	# Load x2[j..j+3]
	# x2 is in rdx
	lea     rax, [rdx + r13*8]
	vmovupd ymm6, YMMWORD PTR [rax]
	vaddpd  ymm6, ymm6, ymm5
	vmovupd YMMWORD PTR [rax], ymm6

	# Advance j
	add     r13, 4
	cmp     r13, r14
	jl      .Lvec_loop

.Lscalar_part:
	# Handle remaining columns j from r10 to n-1
	# r13 is currently r10 (or 0 if n<4)
	cmp     r13, rdi
	jge     .Lreduce

.Lscalar_loop:
	# Load A[i][j]
	lea     rax, [r12 + r13*8]
	vmovsd  xmm2, QWORD PTR [rax]

	# Load y_1[j]
	lea     rax, [rcx + r13*8]
	vmovsd  xmm3, QWORD PTR [rax]

	# Multiply and add to accumulator
	vmulpd  ymm4, ymm2, ymm3
	vextractf128 xmm4, ymm4, 0
	vextractf128 xmm5, ymm0, 0
	vaddsd  xmm5, xmm5, xmm4
	vinsertf128 ymm0, ymm0, xmm5, 0

	# x2[j] += A[i][j] * y_2[i]
	# y_2[i] is in ymm1 (broadcast)
	# A[i][j] is in xmm2
	vmulpd  ymm5, ymm2, ymm1
	vextractf128 xmm6, ymm5, 0

	lea     rax, [rdx + r13*8]
	vmovsd  xmm7, QWORD PTR [rax]
	vaddsd  xmm7, xmm7, xmm6
	vmovsd  QWORD PTR [rax], xmm7

	add     r13, 1
	cmp     r13, rdi
	jb      .Lscalar_loop

.Lreduce:
	# Reduce ymm0 (4 doubles) to a single double
	vextractf128 xmm1, ymm0, 1
	vaddpd  xmm0, xmm0, xmm1

	# Now add to x1[i]
	lea     rax, [rsi + r11*8]
	vmovsd  xmm2, QWORD PTR [rax]
	vaddsd  xmm2, xmm2, xmm0
	vmovsd  QWORD PTR [rax], xmm2

	# Advance to next row
	add     r11, 1
	cmp     r11, rdi
	jb      .Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
