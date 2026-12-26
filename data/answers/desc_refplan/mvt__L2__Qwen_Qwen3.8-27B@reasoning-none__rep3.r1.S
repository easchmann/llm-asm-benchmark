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
	xor     r11, r11          # i = 0

.Lrow_loop:
	# i is in r11
	# Pointer to current row of A: A + i*n*8
	# We'll compute this on the fly using imul, or keep a row pointer.
	# Let's use r12 as the pointer to the start of row i in A.
	# Actually, let's just use the formula: A + r11*rdi*8
	# But rdi is n, so r11*rdi is the offset in elements, times 8 for bytes.
	# Let's use a register for the base of A, which is r9.
	# Row start = r9 + r11 * rdi * 8
	# We can use imul to compute the offset, or keep a pointer.
	# For clarity and to match the plan, let's keep a row pointer.
	# But we need to advance it by n*8 each time.
	# Let's use r12 for the row pointer.
	mov     r12, r9           # r12 = A
	mul     r11, rdi          # rax = r11 * rdi (i * n), but r11 is used as index... wait
	# Better: use lea with a scaled index or just compute the offset.
	# Since n is in rdi, and i is in r11, the byte offset is i * n * 8.
	# Let's use: mov r12, r9; lea r12, [r12 + r11*8*rdi] -> not possible in one go easily with 3 operands for memory unless using index*scale.
	# Let's do: 
	#   mov rax, r11
	#   mul rdi       # rax = i * n
	#   lea r12, [r9 + rax*8]  # r12 = A + i*n*8
	mov     rax, r11
	mul     rdi          # rax = i * n
	lea     r12, [r9 + rax*8]  # r12 = pointer to A[i][0]

	# Initialize dot product accumulator for x1[i]
	vpxor   ymm0, ymm0, ymm0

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
	# r13 is currently r10 (or n if n<4, but then r10=0, so r13=0, and n could be 1,2,3)
	# If n < 4, r10 = 0, so r13 = 0, and we go to scalar loop which runs up to rdi (n)
	cmp     r13, rdi
	jge     .Lreduce

.Lscalar_loop:
	# Load A[i][j]
	lea     rax, [r12 + r13*8]
	vmovsd  xmm2, QWORD PTR [rax]
	vmovddup ymm2, xmm2  # Not needed, we can use vmovsd to ymm? No, vmovsd writes to xmm/ymm low 64. 
	# Actually, for scalar multiply, we can just use vmulpd with the whole ymm if we duplicate, 
	# or use vfmadd? No, let's stick to simple.
	# Since we just need one lane, we can do:
	#   vmovsd ymm2, [addr]  -> ymm2[63:0] = A[i][j], rest undefined/garbage? 
	#   vmovsd ymm3, [y1_addr]
	#   vmulpd ymm4, ymm2, ymm3 -> only low 64 bits matter for the dot product accumulation if we reduce correctly?
	#   But vaddpd ymm0, ymm0, ymm4 will add all 4 lanes. We only want the low 64 bits of ymm4 to be added.
	#   So we must ensure the other lanes are 0 or we only add the low lane.
	#   Better: extract the low double, or use vmulsd and vaddsd? But ymm0 is 256-bit.
	#   Let's use vfmadd231pd? No, we don't want to add all lanes.
	#   Let's use: 
	#   vmulsd xmm4, xmm2, xmm3
	#   Then add xmm4 to xmm0? But ymm0 is a 256-bit accumulator.
	#   We can do: 
	#   vinsertf128 ymm4, ymm4, xmm4, 0? No.
	#   Simplest: keep the accumulator in 128 bits for the scalar part? No, we've already accumulated in 256.
	#   Let's just use vmulpd and then zero out the other lanes? Or use vextractf128 to get the low part of ymm0 at the end.
	#   Actually, if we do vmulpd ymm4, ymm2, ymm3, the other lanes of ymm2 and ymm3 are garbage.
	#   So ymm4 will have garbage in the upper lanes. We don't want to add those.
	#   Solution: use vmovsd to load, then vmulpd is bad. 
	#   Let's use: 
	#   vmovsd ymm2, [A_addr]
	#   vmovsd ymm3, [y1_addr]
	#   vmulpd ymm4, ymm2, ymm3
	#   vextractf128 xmm4, ymm4, 0
	#   vaddsd xmm0, xmm0, xmm4  -> but ymm0 is 256-bit, we can't add to xmm0 directly.
	#   We need to add to the low 64 bits of ymm0.
	#   We can do:
	#   vextractf128 xmm4, ymm0, 0
	#   vaddsd xmm4, xmm4, xmm4_mult_result
	#   vinsertf128 ymm0, ymm0, xmm4, 0
	#   That's expensive.
	#   Alternative: do the entire dot product in 128 bits? But we used 256-bit for the vector part.
	#   Let's just use vfmadd231pd with a mask? No.
	#   Let's use: 
	#   vmulsd xmm4, xmm2, xmm3
	#   Then use vinsertf128 to put it into a ymm, then vaddpd? No.
	#   Let's use vaddsd on the low part of ymm0.
	#   We can use: 
	#   vmovsd xmm4, [A_addr]
	#   vmovsd xmm5, [y1_addr]
	#   vmulsd xmm6, xmm4, xmm5
	#   vextractf128 xmm7, ymm0, 0
	#   vaddsd xmm7, xmm7, xmm6
	#   vinsertf128 ymm0, ymm0, xmm7, 0
	#   That works but is slow.
	#   Alternatively, we can just use vmulpd and assume the other lanes don't matter if we reduce correctly? No, they do.
	#   Let's use a different approach for the scalar part: use 128-bit ops for the dot product accumulation in the scalar part, but we already have ymm0.
	#   Actually, we can just use vfmadd231pd with ymm0 and a ymm that has the product in the low lane and zeros in the others.
	#   Let's do:
	#   vmovsd xmm4, [A_addr]
	#   vmovsd xmm5, [y1_addr]
	#   vmulsd xmm6, xmm4, xmm5
	#   vzeroupper -> no, that kills other ymms.
	#   Let's just use the vextract/vinsert method. It's correct.
	
	lea     rax, [r12 + r13*8]
	vmovsd  xmm2, QWORD PTR [rax]
	
	lea     rax, [rcx + r13*8]
	vmovsd  xmm3, QWORD PTR [rax]
	
	vmulpd  ymm4, ymm2, ymm3   # Only low 64 bits of ymm4 are correct
	vextractf128 xmm4, ymm4, 0
	vextractf128 xmm5, ymm0, 0
	vaddsd  xmm5, xmm5, xmm4
	vinsertf128 ymm0, ymm0, xmm5, 0

	# x2[j] += A[i][j] * y_2[i]
	# y_2[i] is in ymm1 (broadcast)
	# A[i][j] is in ymm2 (low 64)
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
