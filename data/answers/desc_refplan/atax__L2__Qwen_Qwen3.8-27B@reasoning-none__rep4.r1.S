	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	# Compute n_aligned = n & -4 (largest multiple of 4 <= n)
	mov r11, rsi
	and r11, -4

	# rdi = m (loop counter for rows)
	# rsi = n (original, for scalar remainder)
	# rdx = A (start)
	# rcx = x (start)
	# r8  = y (start)
	# r9  = tmp (start)

	# --- Clear y ---
	# Vector part: store 4 zeros at a time
	mov r10, r8          # r10 = current pointer in y
	mov r12, r11        # r12 = count (number of elements to clear in vector part)
	shr r12, 2          # number of 4-element chunks

	cmp r12, 0
	jle .Lclear_y_scalar_start

.Lclear_y_vec:
	vpxor ymm0, ymm0, ymm0
	vmovupd ymm0, (r10)
	add r10, 32
	dec r12
	jnz .Lclear_y_vec

.Lclear_y_scalar_start:
	# Scalar part: clear remaining elements
	# r10 currently points to y + n_aligned * 8
	mov r12, rsi
	sub r12, r11        # r12 = n - n_aligned = scalar remainder count
	cmp r12, 0
	jle .Lrow_loop_start

.Lclear_y_scalar:
	vpxor xmm0, xmm0, xmm0
	vmovsd xmm0, (r10)
	add r10, 8
	dec r12
	jnz .Lclear_y_scalar

.Lrow_loop_start:
	# rdx = A + row_offset (starts at A)
	# r9  = tmp (current position)
	# r8  = y (start)
	# rsi = n
	# r11 = n_aligned
	# rdi = m (remaining rows)

.Lrow_loop:
	test rdi, rdi
	jle .Ldone

	# --- Dot product: s = sum_j A[i][j] * x[j] ---
	# Use rdx as row pointer, rcx as x pointer
	mov r13, rdx        # save row start
	mov r14, rcx        # save x start

	vpxor ymm0, ymm0, ymm0

	# Vector part of dot product
	mov r10, rdx        # row pointer
	mov r12, rcx        # x pointer
	mov r15, r11        # count for vector part

	cmp r15, 0
	jle .Ldot_scalar

.Ldot_vec:
	vmovupd ymm1, (r10)
	vmovupd ymm2, (r12)
	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1
	add r10, 32
	add r12, 32
	sub r15, 4
	cmp r15, 0
	jg .Ldot_vec

.Ldot_scalar:
	mov r10, rdx
	mov r12, rcx
	# Advance past the vector part
	mov r15, r11
	shl r15, 3          # r15 = n_aligned * 8
	add r10, r15
	add r12, r15

	mov r15, rsi
	sub r15, r11        # scalar remainder count
	cmp r15, 0
	jle .Ldot_reduce

.Ldot_scalar_loop:
	vmovsd xmm1, (r10)
	vmovsd xmm2, (r12)
	vmulsd xmm1, xmm1, xmm2
	vaddsd ymm0, ymm0, xmm1
	add r10, 8
	add r12, 8
	dec r15
	jnz .Ldot_scalar_loop

.Ldot_reduce:
	# Reduce ymm0 to a single scalar in the low 64 bits
	# ymm0 = [a, b, c, d]
	# Move upper 128 bits (c, d) to xmm1
	vextractf128 xmm1, ymm0, 1
	vaddpd xmm0, xmm0, xmm1
	# Now xmm0 = [a+c, b+d]
	# Add upper 64 bits of xmm0 to lower 64 bits
	vpermilpd xmm1, xmm0, 0x01
	vaddsd xmm0, xmm0, xmm1
	# xmm0 now contains the sum

	# Store s to tmp
	vmovsd xmm0, (r9)
	add r9, 8

	# --- Update y: y[j] += A[i][j] * s ---
	# Broadcast s to ymm0
	vbroadcastsd ymm0, (r9 - 8)

	# Vector part of y update
	mov r10, r13        # row start
	mov r12, r8         # y start
	mov r15, r11

	cmp r15, 0
	jle .Ly_update_scalar

.Ly_update_vec:
	vmovupd ymm1, (r10)
	vmulpd ymm1, ymm1, ymm0
	vaddpd ymm2, (r12), ymm1
	vmovupd (r12), ymm2
	add r10, 32
	add r12, 32
	sub r15, 4
	cmp r15, 0
	jg .Ly_update_vec

.Ly_update_scalar:
	mov r10, r13
	mov r12, r8
	mov r15, r11
	shl r15, 3
	add r10, r15
	add r12, r15

	mov r15, rsi
	sub r15, r11
	cmp r15, 0
	jle .Lnext_row

.Ly_update_scalar_loop:
	vmovsd xmm1, (r10)
	vmulsd xmm1, xmm1, xmm0
	vaddsd xmm2, (r12), xmm1
	vmovsd (r12), xmm2
	add r10, 8
	add r12, 8
	dec r15
	jnz .Ly_update_scalar_loop

.Lnext_row:
	# Advance to next row
	lea rdx, [rdx + rsi*8]
	dec rdi
	jmp .Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
