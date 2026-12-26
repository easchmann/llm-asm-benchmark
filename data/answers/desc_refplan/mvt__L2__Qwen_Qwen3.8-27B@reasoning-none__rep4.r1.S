	.text
	.globl mvt
	.type mvt, @function

mvt:
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	# Save r11 for use as row index
	push r11

	# Set up registers
	mov r10, rdi          # r10 = n
	xor r11, r11          # r11 = row index i = 0

	# r9 = pointer to current row of A (starts at A)
	# rcx = y_1 base
	# rdx = x2 base
	# rsi = x1 base
	# r8  = y_2 base

	# We need to save y_1 base and x2 base since we'll advance rcx and rdx
	# in the inner loops and need to reset them each row.
	# Use r12 for y_1 base, r13 for x2 base.
	push r12
	push r13
	mov r12, rcx          # r12 = y_1 base
	mov r13, rdx          # r13 = x2 base

.Louter:
	# r11 = i (current row index)
	# r9 = pointer to A[i*n] (start of current row)

	# Clear dot product accumulator
	vpxor ymm2, ymm2, ymm2

	# Reset pointers for this row
	mov rcx, r12          # rcx = y_1 base
	mov rdx, r13          # rdx = x2 base

	# Broadcast y_2[i] into ymm3
	lea rax, [r8 + r11*8]
	vpbroadcastsd ymm3, [rax]

	# Compute the end of the vector portion (first n & -4 elements)
	mov rax, r10
	and rax, -4
	imul rax, 8
	add rax, r9               # rax = r9 + 8*(n&-4), end of vector portion

	# Vector loop: process 4 doubles at a time while r9 < rax
.Lvec_loop:
	cmp r9, rax
	jge .Lscalar_start

	# Load 4 doubles from A row and y_1
	vmovupd ymm4, [r9]
	vmovupd ymm5, [rcx]

	# ymm4 = A * y_1
	vmulpd ymm4, ymm4, ymm5
	vaddpd ymm2, ymm2, ymm4

	# x2 contribution: x2[j..j+3] += A[j..j+3] * y_2[i]
	vmovupd ymm5, [rdx]
	vmovupd ymm4, [r9]       # reload A
	vmulpd ymm4, ymm4, ymm3  # ymm4 = A * y_2[i]
	vaddpd ymm5, ymm5, ymm4  # ymm5 = x2 + A * y_2[i]
	vmovupd [rdx], ymm5

	# Advance pointers
	add r9, 32
	add rcx, 32
	add rdx, 32
	jmp .Lvec_loop

.Lscalar_start:
	# Scalar tail: process remaining elements
	# Number of scalar elements = n - (n & -4) = n & 3
	mov rax, r10
	and rax, 3

.Lscalar_loop:
	test rax, rax
	jz .Lscalar_done

	# y_2[i] for scalar part - load into xmm5
	lea rax, [r8 + r11*8]
	movsd xmm5, [rax]        # xmm5 = y_2[i]

	# x2[j] += A[i][j] * y_2[i]
	movsd xmm4, [r9]
	mulsd xmm4, xmm5         # xmm4 = A * y_2[i]
	movsd xmm0, [rdx]
	addsd xmm0, xmm0, xmm4   # xmm0 = x2 + A * y_2[i]
	movsd [rdx], xmm0

	# sum += A[i][j] * y_1[j]
	movsd xmm4, [r9]
	mulsd xmm4, [rcx]
	addsd ymm2, ymm2, xmm4

	# Advance
	add r9, 8
	add rcx, 8
	add rdx, 8
	dec rax
	jmp .Lscalar_loop

.Lscalar_done:
	# Reduce ymm2 to scalar
	# ymm2 has 4 doubles: s0, s1, s2, s3
	# Extract low and high 128-bit halves
	vmovlhps xmm4, ymm2, ymm2   # xmm4 = (s0, s1)
	vmovhps  xmm5, ymm2          # xmm5 = (s2, s3)
	vaddpd   xmm4, xmm4, xmm5   # xmm4 = (s0+s2, s1+s3)
	vmovshdup xmm5, xmm4         # xmm5 = (s0+s2, s0+s2)
	vaddsd   xmm4, xmm4, xmm5   # xmm4 low = s0+s2+s1+s3

	# x1[i] += sum
	lea rax, [rsi + r11*8]
	addsd [rax], xmm4

	# Advance to next row
	inc r11
	cmp r11, r10
	jl .Louter

	# Clean up
	vzeroupper
	pop r13
	pop r12
	pop r11
	ret
	.size mvt, .-mvt
