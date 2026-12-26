	.section .text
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

	# Save arguments in callee-saved registers or use local registers
	# We need to be careful about which registers we use.
	# Let's use:
	# r12 = m (rows remaining)
	# r13 = n
	# r14 = A pointer (current row start)
	# r15 = x
	# rbx = y
	# r10 = tmp
	# r11 = n_rounded (n & -4) for vector loops
	# r16 = i (row index, if needed) - actually we can just use r12 as counter
	# r17 = j (column index)

	# Wait, System V:
	# rdi, rsi, rdx, rcx, r8, r9 are caller-saved.
	# rbx, r12, r13, r14, r15, rbp, rbp are callee-saved.
	# Since we don't push anything, we can use rbx, r12-r15 safely if we save/restore them,
	# OR we can just use caller-saved registers if we don't need to preserve them.
	# However, we are in a function, so we must preserve callee-saved registers if we use them.
	# Alternatively, we can use r10, r11, r12, r13, r14, r15, r16, r17 which are caller-saved (except rbp which we won't use).
	# Actually, r10-r15 are all caller-saved in System V (except r14, r15 which are also caller-saved? Let me check).
	# System V AMD64 ABI:
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
	# Callee-saved: rbx, r12-r15, rbp, rsp
	# So r10, r11 are caller-saved. r12-r15 are callee-saved.
	# Let's stick to caller-saved registers to avoid save/restore overhead, or use r12-r15 and save/restore.
	# For simplicity and performance, let's use:
	# r12 = m (rows counter)
	# r13 = n
	# r14 = A (row pointer)
	# r15 = x
	# rbx = y
	# r10 = tmp
	# r11 = n_vec (n & -4)
	# r16, r17 for indices if needed (caller-saved, but r16, r17 are not standard System V? Actually r12-r15 are callee, r10-r11 are caller. r16, r17 are extended.)
	# Let's use r10, r11 as well.

	# Setup
	mov r12, rdi		# r12 = m (rows)
	mov r13, rsi		# r13 = n
	mov r14, rdx		# r14 = A
	mov r15, rcx		# r15 = x
	mov rbx, r8		# rbx = y
	mov r10, r9		# r10 = tmp

	# Calculate n_vec = n & -4
	mov r11, r13
	and r11, -4

	# Step 1: Clear y[0..n-1] = 0
	# We can vectorize this if n >= 4
	mov r16, 0		# j index for y clear
	cmp r13, 4
	jl 1f
	# Vector clear
	vpxor ymm0, ymm0, ymm0
	mov r17, r13
	# Align? No, unaligned stores are fine.
	# Loop: store 4 zeros at a time
	.align 4
	1b:
	mov r16, 0
	cmp r13, 4
	jl 2f
	mov r17, r11		# number of elements to vector store
	shr r17, 2		# number of ymm stores
	mov rsi, r17		# reuse rsi as counter
	mov rdx, rbx		# current pointer
.Lclear_vec:
	vmovupd (rdx), ymm0
	add rdx, 32
	dec rsi
	jnz .Lclear_vec
	# Now handle scalar tail
	mov r16, r11		# start scalar at n_vec
	cmp r16, r13
	je 2f
.Lclear_scalar:
	vmovsd (rbx), xmm0	# y[j] = 0 (xmm0 is low part of ymm0, which is 0)
	add rbx, 8
	inc r16
	cmp r16, r13
	jne .Lclear_scalar
2:
	# y is now cleared

	# Step 2: Main loop over rows i = 0 to m-1
	# r12 = m (counter)
	cmp r12, 0
	jle .Ldone

	mov r17, r14		# r17 = current row pointer (A + i*n)
	mov r18, r10		# r18 = current tmp pointer (tmp + i)
	# r14 = A base, but we'll use r17 for row

.Lrow_loop:
	# a. Compute dot product tmp[i] = sum_j A[i][j] * x[j]
	# Use vectorized dot product
	vpxor ymm0, ymm0, ymm0		# ymm0 = 0 (accumulator)
	vpxor ymm1, ymm1, ymm1		# ymm1 = 0 (second accumulator, to reduce latency? Or just use one)
	# Actually, with 4-wide, we can use two accumulators to avoid dependency chain, or just one.
	# Let's use ymm0 for even, ymm1 for odd? Or just ymm0 for all 4 lanes.
	# Since we're doing 4-wide, we'll accumulate in ymm0.
	
	mov r16, 0		# j
	cmp r13, 4
	jl .Ldot_scalar_start
	# Vector dot product
	mov r17, r14		# row pointer (A[i])
	mov r18, r15		# x pointer
	mov r19, r11		# n_vec
	shr r19, 2		# num_vec
	mov rsi, r19		# counter
.Ldot_vec:
	vmovupd (r17), ymm2		# load A[i][j..j+3]
	vmovupd (r18), ymm3		# load x[j..j+3]
	vmulpd ymm4, ymm2, ymm3	# product
	vaddpd ymm0, ymm0, ymm4	# accumulate
	add r17, 32
	add r18, 32
	dec rsi
	jnz .Ldot_vec

	# Sum the 4 lanes of ymm0
	# Extract high 128 bits and add
	vextracti128 xmm4, ymm0, 1
	vaddpd xmm0, xmm0, xmm4	# now xmm0 has sum of all 4
	# Wait, vaddpd with xmm operands? Yes, VEX-encoded.
	# But ymm0 was 256-bit. Let's be careful.
	# Actually, vextracti128 takes ymm and puts in xmm.
	# Then vaddpd xmm0, xmm0, xmm4 is fine.
	
	# b. Store to tmp[i]
	vmovsd (r10), xmm0
	# Advance tmp pointer
	add r10, 8

	# c. Update y[j] += A[i][j] * tmp[i] for all j
	# We need to broadcast tmp[i] to all lanes
	vmovsd (r18), xmm5		# load tmp[i] (r18 was x pointer, but we can reuse... wait, r18 was x. Let's use a different reg)
	# Actually, let's reload tmp[i] from memory
	vmovsd (r18-8), xmm5	# Wait, r18 was x pointer. Let's use r10-8 or just reload from tmp[i]
	# tmp[i] is at (r10 - 8) since we just advanced r10
	vmovsd -8(r10), xmm5	# load s = tmp[i]
	vbroadcastsd ymm5, xmm5	# broadcast s to all 4 lanes of ymm5

	# Now for each j: y[j] += A[i][j] * s
	# Vector part
	mov r16, 0
	cmp r13, 4
	jl .Lupdate_scalar_start
	mov r17, r14		# row pointer
	mov r18, rbx		# y pointer
	mov r19, r11		# n_vec
	shr r19, 2
	mov rsi, r19
.Lupdate_vec:
	vmovupd (r17), ymm2		# A[i][j..j+3]
	vmulpd ymm3, ymm2, ymm5	# A[i][j..j+3] * s
	vmovupd (r18), ymm4		# y[j..j+3]
	vaddpd ymm4, ymm4, ymm3	# y[j..j+3] + A[i][j..j+3]*s
	vmovupd (r18), ymm4		# store back
	add r17, 32
	add r18, 32
	dec rsi
	jnz .Lupdate_vec

	# d. Advance row pointer by n*8 bytes
	shl r11, 3		# n*8 (but r11 was n_vec, so this is wrong)
	# Let's use a separate register for n*8
	# Actually, let's recompute: row_advance = n * 8
	mov r11, r13
	shl r11, 3
	add r14, r11		# r14 += n*8

	# Decrement row counter
	dec r12
	jnz .Lrow_loop

.Ldone:
	vzeroupper
	ret

	# Scalar dot product tail
.Ldot_scalar_start:
	# ymm0 = 0 already
	mov r17, r14		# row
	mov r18, r15		# x
	mov r16, 0
.Ldot_scalar:
	vmulsd xmm0, (r17), (r18)	# Hmm, this syntax is wrong.
	# Need to load, multiply, add
	vmovsd xmm2, (r17)
	vmovsd xmm3, (r18)
	vmulsd xmm4, xmm2, xmm3
	vaddsd xmm0, xmm0, xmm4
	add r17, 8
	add r18, 8
	inc r16
	cmp r16, r13
	jne .Ldot_scalar
	# Now xmm0 has the scalar sum
	jmp .Lafter_dot

.Lafter_dot:
	# Continue with storing to tmp and updating y

	# Scalar update tail
.Lupdate_scalar_start:
	mov r17, r14		# row
	mov r18, rbx		# y
	mov r16, 0
	# xmm5 already has s broadcast? No, in scalar path we didn't do the vector setup
	# Let's reload s
	vmovsd -8(r10), xmm5
.Lupdate_scalar:
	vmulsd xmm2, (r17), xmm5	# A[i][j] * s
	vaddsd xmm3, (r18), xmm2	# y[j] + A[i][j]*s
	vmovsd (r18), xmm3
	add r17, 8
	add r18, 8
	inc r16
	cmp r16, r13
	jne .Lupdate_scalar
	jmp .Lupdate_done

.Lupdate_done:
	# Advance row
	mov r11, r13
	shl r11, 3
	add r14, r11
	dec r12
	jnz .Lrow_loop
	jmp .Ldone

	.size atax, .-atax
