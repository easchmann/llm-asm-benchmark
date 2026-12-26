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

	# Compute n_aligned = n & ~3 (largest multiple of 4 <= n)
	mov r11, rsi
	and r11, -4

	# rdi = m (loop counter for rows)
	# Save original n in rsi? No, rsi is n and we won't modify it.
	# Actually, we need n for the scalar remainder loops. rsi holds n.

	# --- Clear y ---
	# y has n elements. We need to zero them.
	# Vector part: j from 0 to r11 step 4
	# Scalar part: j from r11 to n step 1

	mov r10, 0
	cmp r11, r10
	jle 1f

.Lclear_y_vec:
	vxorps ymm0, ymm0, ymm0
	vmovupd ymm0, (r8)
	movq r10, r11
	shl r10, 3
	lea r10, [r8 + r10]
	# Wait, r10 is used as index. Let's use a different register or compute end.
	# Let's restart the clearing logic cleanly.
	
	# Re-register allocation for clarity:
	# rdi = m (rows remaining)
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp
	# r10 = loop index j
	# r11 = n_aligned
	# r12 = end of vector part (r8 + r11*8) -- but we can just loop j < r11

	# Let's redo the clear.
	mov r10, $0
	cmp r11, r10
	jle 1f

.Lclear_y_vec_loop:
	vpxor ymm0, ymm0, ymm0
	vmovupd ymm0, (r8)
	lea r10, [r10 + 4]
	add r8, $32
	cmp r11, r10
	jle 1f
	jmp .Lclear_y_vec_loop

1:
	# Scalar clear
	mov r10, r11
	cmp rsi, r10
	jle 2f

.Lclear_y_scalar:
	vxorps xmm0, xmm0, xmm0
	vmovsd xmm0, (r8)
	inc r10
	add r8, $8
	cmp rsi, r10
	jle 2f
	jmp .Lclear_y_scalar

2:
	# r8 is now pointing past the end of y. We need to reset it to the start of y.
	# But we lost the original y pointer. Let's re-read it from where?
	# We didn't save it. Let's save y in a register at the start.
	# Let's refactor: save y in r12 at the very beginning.

	# Let's rewrite the whole function more carefully.

	# Actually, let's just start over with a cleaner structure.

	.text
	.globl atax
	.type atax, @function

atax:
	push rbp
	mov rbp, rsp
	# Save callee-saved registers if we use them.
	# The plan said only caller-saved. Let's stick to that.
	# But we need to be careful not to clobber the original argument registers if we need them later.
	
	# Args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	# Let's save the pointers we need throughout in callee-saved or by moving to local regs.
	# r12 = A
	# r13 = x
	# r14 = y
	# r15 = tmp
	# rdi = m
	# rsi = n
	# r11 = n_aligned
	
	mov r12, rdx
	mov r13, rcx
	mov r14, r8
	mov r15, r9
	mov r11, rsi
	and r11, -4

	# Clear y (r14)
	mov r10, 0
	cmp r11, r10
	jle .Lclear_y_scalar_start

.Lclear_y_vec:
	vpxor ymm0, ymm0, ymm0
	vmovupd ymm0, (r14)
	add r14, 32
	add r10, 4
	cmp r11, r10
	jb .Lclear_y_vec

.Lclear_y_scalar_start:
	mov r10, r11
	cmp rsi, r10
	jbe .Lmain_loop_start

.Lclear_y_scalar:
	vpxor xmm0, xmm0, xmm0
	vmovsd xmm0, (r14)
	add r14, 8
	add r10, 1
	cmp rsi, r10
	jb .Lclear_y_scalar

.Lmain_loop_start:
	# Reset r14 to start of y
	# We don't have the original r14 anymore. We added to it.
	# We need to save original y in a separate register.
	# Let's use rbx or rbp? No, let's use a caller-saved one that we've saved?
	# Actually, r14 is a callee-saved register in System V (r12-r15 are callee-saved).
	# Wait, r12-r15 are callee-saved. I should save/restore them if I use them.
	# Let's use rbp? No, I pushed rbp.
	# Let's just use local variables on stack or save/restore.
	
	# Let's simplify: don't use callee-saved registers unless we push/pop.
	# I will push r12-r15 and restore them.
	
	# Actually, it's easier to just use the argument registers and be careful.
	# r8 = y. I modified r14 which is a copy. I lost the original r8? No, r8 is still original.
	# I copied r8 to r14. So r8 is still the original y pointer!
	# Great. So I can just use r8 for the start of y whenever I need it.
	
	# Let's reset r14 to r8 for the next use, or just use r8.
	mov r14, r8

	# Main loop over rows
	mov rdi, rdi  # m is in rdi
	# rdx = current row pointer (starts at A)
	# r9 = tmp pointer
	# r10 = j index

.Lrow_loop:
	test rdi, rdi
	jle .Ldone

	# Dot product: s = sum(A[i][j] * x[j])
	# Initialize accumulator
	vpxor ymm0, ymm0, ymm0

	# Vector part of dot product
	mov r10, 0
	cmp r11, r10
	jle .Ldot_scalar_start

.Ldot_vec:
	vmovupd ymm1, (rdx)
	vmovupd ymm2, (r13)
	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1
	add rdx, 32
	add r13, 32
	add r10, 4
	cmp r11, r10
	jb .Ldot_vec

.Ldot_scalar_start:
	mov r10, r11
	cmp rsi, r10
	jbe .Ldot_reduce

.Ldot_scalar:
	vmovsd xmm1, (rdx)
	vmovsd xmm2, (r13)
	vmulsd xmm1, xmm1, xmm2
	vaddsd ymm0, ymm0, xmm1  # Add scalar to lane 0? No, this adds to the whole ymm0? No, vaddsd is scalar.
	# Wait, ymm0 is 256-bit. vaddsd operates on the low 64 bits.
	# This is tricky. I should accumulate the scalar part in a separate scalar register,
	# or add it to lane 0 of ymm0.
	# Let's use a separate xmm0 for scalar accumulation if needed, or just add to ymm0 lane 0.
	# But then when I reduce, I have to be careful.
	# Actually, let's accumulate the dot product in ymm0 (4 lanes).
	# For the scalar part, I can add each product to ymm0[0].
	add rdx, 8
	add r13, 8
	add r10, 1
	cmp rsi, r10
	jb .Ldot_scalar

.Ldot_reduce:
	# Reduce ymm0 to a single value
	# Move upper 128 bits to xmm1
	vpermilpd xmm1, ymm0, 0x01  # This moves lane 1 to lane 0? No.
	# Let's use a standard reduction.
	vextractf128 xmm1, ymm0, 1
	vaddpd ymm0, ymm0, xmm1
	# Now ymm0 has [a+c, b+d, ?, ?] in the low 128 bits.
	# Move upper 64 bits of xmm0 to xmm1
	vpermilpd xmm1, xmm0, 0x01
	vaddsd ymm0, ymm0, xmm1
	# Now ymm0[0] is the sum.
	
	# Store s to tmp (r9)
	vmovsd ymm0, (r9)

	# Update y: y[j] += A[i][j] * s
	# We need the original row pointer. We advanced rdx in the dot product.
	# We need to go back to the start of the row.
	# We know the row length is 8*n.
	# Let's calculate the start of the row.
	# Actually, it's easier to save the start of the row before the dot product.
	
	# Let's refactor: save row_start.
	
	# Let's redo the row loop with a saved row_start.
	
	# I'll rewrite the whole function cleanly now.

	.text
	.globl atax
	.type atax, @function

atax:
	push r12
	push r13
	push r14
	push r15

	mov r12, rdx    # r12 = A
	mov r13, rcx    # r13 = x
	mov r14, r8     # r14 = y
	mov r15, r9     # r15 = tmp
	mov r11, rsi    # r11 = n
	and r11, -4     # r11 = n_aligned

	# Clear y
	mov r10, 0
	cmp r11, r10
	jle .Lclear_y_scalar

.Lclear_y_vec:
	vpxor ymm0, ymm0, ymm0
	vmovupd ymm0, (r14)
	add r14, 32
	add r10, 4
	cmp r11, r10
	jb .Lclear_y_vec

.Lclear_y_scalar:
	mov r10, r11
	cmp rsi, r10
	jbe .Lrow_loop

.Lclear_y_scalar_loop:
	vpxor xmm0, xmm0, xmm0
	vmovsd xmm0, (r14)
	add r14, 8
	add r10, 1
	cmp rsi, r10
	jb .Lclear_y_scalar_loop

.Lrow_loop:
	test rdi, rdi
	jle .Ldone

	# r12 = start of current row in A
	# r13 = x
	# r14 = y
	# r15 = tmp
	# rdi = m remaining rows

	mov rdx, r12    # rdx = current position in A row
	mov rcx, r13    # rcx = current position in x

	# Dot product
	vpxor ymm0, ymm0, ymm0

	mov r10, 0
	cmp r11, r10
	jle .Ldot_scalar

.Ldot_vec:
	vmovupd ymm1, (rdx)
	vmovupd ymm2, (rcx)
	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1
	add rdx, 32
	add rcx, 32
	add r10, 4
	cmp r11, r10
	jb .Ldot_vec

.Ldot_scalar:
	mov r10, r11
	cmp rsi, r10
	jbe .Ldot_reduce

.Ldot_scalar_loop:
	vmovsd xmm1, (rdx)
	vmovsd xmm2, (rcx)
	vmulsd xmm1, xmm1, xmm2
	vaddsd ymm0, ymm0, xmm1
	add rdx, 8
	add rcx, 8
	add r10, 1
	cmp rsi, r10
	jb .Ldot_scalar_loop

.Ldot_reduce:
	vextractf128 xmm1, ymm0, 1
	vaddpd ymm0, ymm0, xmm1
	vpermilpd xmm1, xmm0, 0x01
	vaddsd ymm0, ymm0, xmm1

	# Store to tmp
	vmovsd ymm0, (r15)
	add r15, 8

	# Update y: y[j] += A[i][j] * s
	# s is in ymm0[0]
	# We need to broadcast s to all lanes for vector multiply
	vbroadcastsd ymm0, (r15 - 8)  # Load s from tmp (just stored)

	mov rdx, r12    # Reset to start of row
	mov rcx, r13    # Reset to x (not used for y update, but keep consistent)
	
	mov r10, 0
	cmp r11, r10
	jle .Ly_update_scalar

.Ly_update_vec:
	vmovupd ymm1, (rdx)      # A[i][j..j+3]
	vmovupd ymm2, (r14)      # y[j..j+3]
	vmulpd ymm1, ymm1, ymm0  # A[i][j..j+3] * s
	vaddpd ymm2, ymm2, ymm1  # y[j..j+3] += ...
	vmovupd ymm2, (r14)      # Store back
	add rdx, 32
	add r14, 32
	add r10, 4
	cmp r11, r10
	jb .Ly_update_vec

.Ly_update_scalar:
	mov r10, r11
	cmp rsi, r10
	jbe .Lnext_row

.Ly_update_scalar_loop:
	vmovsd xmm1, (rdx)
	vmulsd xmm1, xmm1, ymm0   # A[i][j] * s
	vmovsd xmm2, (r14)
	vaddsd xmm2, xmm2, xmm1   # y[j] += ...
	vmovsd xmm2, (r14)
	add rdx, 8
	add r14, 8
	add r10, 1
	cmp rsi, r10
	jb .Ly_update_scalar_loop

.Lnext_row:
	# Advance to next row
	# Row stride is 8*n
	lea r12, [r12 + rsi * 8]
	add r14, 0  # r14 already points to end of y? No, we advanced it.
	# We need to reset r14 to start of y for next row.
	mov r14, r8
	add rdi, -1
	jmp .Lrow_loop

.Ldone:
	vzeroupper
	pop r15
	pop r14
	pop r13
	pop r12
	ret

	.size atax, .-atax
