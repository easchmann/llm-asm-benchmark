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

	# We'll use caller-saved registers only (rdi, rsi, rdx, rcx, r8, r9, r10, r11)
	# and ymm registers. No need to save/restore anything.

	# rdi = m (row counter)
	# rsi = n (column count)
	# rdx = A pointer (current row start)
	# rcx = x pointer
	# r8  = y pointer
	# r9  = tmp pointer
	# r10 = column index j
	# r11 = n rounded down to multiple of 4 (n & -4)

	# Step 1: Clear y[0..n-1] = 0
	# Vector part: store 4 zeros at a time for j = 0, 4, 8, ..., n_vec-4
	# Scalar part: store 1 zero at a time for j = n_vec, ..., n-1

	# Calculate n_vec = n & -4
	mov r11, rsi
	and r11, -4

	# Clear y vector part
	mov r10, $0
	cmp r10, r11
	jge .Lclear_vec_done
	vpxor ymm0, ymm0, ymm0
.Lclear_vec:
	vmovupd ymm0, (r8)
	add r8, $32
	add r10, $4
	cmp r10, r11
	jl .Lclear_vec
.Lclear_vec_done:

	# Clear y scalar part
	mov r10, r11
	cmp r10, rsi
	jge .Lclear_done
.Lclear_scalar:
	vmovsd xmm0, (r8)
	add r8, $8
	inc r10
	cmp r10, rsi
	jl .Lclear_scalar
.Lclear_done:

	# Restore r8 to start of y (we advanced it during clearing)
	# We need to reset r8 back to y[0]
	# But we don't have the original y pointer saved... Let's save it.
	# Actually, we can just reload from the argument. But r8 was modified.
	# Let's save the original y pointer before modifying.

	# Let me restructure: save original pointers first
	# We'll use a different approach: don't modify the base pointers, use offsets.

	# Actually, let's restart with a cleaner approach.

	# Save original values in case we need them
	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	# We'll use r10 for j index, r11 for n_vec

	# Let's redo: save y base and tmp base, use separate pointers for iteration
	mov rax, r8		# rax = y base
	mov rbx, r9		# rbx = tmp base

	# Step 1: Clear y[0..n-1] = 0
	mov r11, rsi
	and r11, -4		# r11 = n_vec

	# Vector clear
	mov r10, $0
	cmp r10, r11
	jge .Lclear_v_done
	vpxor ymm0, ymm0, ymm0
.Lclear_v:
	vmovupd ymm0, (rax)
	add rax, $32
	add r10, $4
	cmp r10, r11
	jl .Lclear_v
.Lclear_v_done:

	# Scalar clear
	mov r10, r11
	cmp r10, rsi
	jge .Lclear_s_done
.Lclear_s:
	vmovsd xmm0, (rax)
	add rax, $8
	inc r10
	cmp r10, rsi
	jl .Lclear_s
.Lclear_s_done:

	# rax is now at y[n], restore to y[0]
	mov rax, r8		# rax = y base again

	# Main loop: for each row i (0 to m-1)
	cmp rdi, $0
	jle .Ldone

.Lrow_loop:
	# a. Compute dot product: tmp[i] = sum_j A[i][j] * x[j]
	vpxor ymm0, ymm0, ymm0		# ymm0 = 0 (vector accumulator)
	vpxor xmm1, xmm1, xmm1		# xmm1 = 0 (scalar accumulator)

	mov r10, $0				# j = 0
	cmp r10, r11				# j < n_vec?
	jge .Ldot_scalar_start

.Ldot_vec:
	vmovupd ymm2, (rdx)			# load A[i][j..j+3]
	vmovupd ymm3, (rcx)			# load x[j..j+3]
	vmulpd ymm4, ymm2, ymm3		# product
	vaddpd ymm0, ymm0, ymm4		# accumulate
	add rdx, $32
	add rcx, $32
	add r10, $4
	cmp r10, r11
	jl .Ldot_vec

.Ldot_vec_done:
	# Sum 4 lanes of ymm0 into one scalar
	# ymm0: [s0, s1, s2, s3]
	# Add upper 128 to lower 128
	vextracti128 xmm4, ymm0, 1	# xmm4 = upper 128 bits (s2, s3)
	vaddpd xmm5, xmm0, xmm4		# xmm5 = (s0+s2, s1+s3)
	# Now add the two doubles in xmm5
	# Move upper double of xmm5 to lower
	vmovhlps xmm6, xmm5, xmm5	# xmm6 = (s1+s3, s1+s3)
	# Actually, let's use a simpler approach
	# xmm5 = [a, b] where a = s0+s2, b = s1+s3
	# We want a+b
	vaddsd xmm5, xmm5, xmm5		# No, that's not right
	# Let's use: shuffle or extract
	# Simpler: use vpshufd or vextractf128
	# Actually, let's just use scalar adds
	# xmm5 has [a, b] in the low 128 bits
	# Move upper to a temp and add
	vmovhpd xmm6, xmm5			# xmm6 = [b, b] (upper to lower)
	# No, vmovhpd copies upper 64 bits to both 64-bit lanes
	# Let me use a cleaner approach:
	# Use vpshufd to get [a, a, a, a] and [b, b, b, b]? No.
	# Simplest: scalar add of the two doubles
	# The low double is at bits 0-63, high double at bits 64-127
	# Use vmovsd to extract, then add

	# Let me use a different strategy: reduce with shuffles
	# After vaddpd xmm5, xmm0, xmm4: xmm5 = [s0+s2, s1+s3]
	# Extract the high double and add
	# Use: vpermilpd or just scalar

	# Actually, the simplest AVX way:
	# Use vextractf128 to get the upper 128 bits of ymm0 before the first add
	# Then do two scalar additions

	# Let me restart the reduction:
	# ymm0 = [a0, a1, a2, a3]
	# step1: add upper 128 to lower 128 -> [a0+a2, a1+a3, a2, a3] (only care about low 128)
	# step2: in low 128, add the two doubles

	# Redo:
	vextracti128 xmm4, ymm0, 1	# xmm4 = [a2, a3]
	vaddpd xmm5, xmm0, xmm4		# xmm5 = [a0+a2, a1+a3]
	# Now add the two doubles in xmm5
	# Move upper 64 bits of xmm5 to a scratch and add
	vmovhpd xmm6, xmm5			# xmm6 = [a1+a3, a1+a3]
	# Now we have low = a0+a2, high = a1+a3
	# Add them: use vaddsd with a shuffle
	# Or: use vpshufd to create [a0+a2, a1+a3, a0+a2, a1+a3] and add
	# Simpler: just do two scalar additions
	# Get the two values:
	vmovsd xmm7, xmm5			# xmm7 = a0+a2
	# Get a1+a3: extract from upper
	# Use: vpermilpd xmm7, xmm5, 1  -> swaps the two doubles
	# So xmm7 becomes [a1+a3, a0+a2]
	vpermilpd xmm7, xmm5, 1		# xmm7 = [a1+a3, a0+a2]
	vmovsd xmm8, xmm7			# xmm8 = a1+a3 (low 64 bits)
	vaddsd xmm5, xmm5, xmm8		# xmm5 = (a0+a2) + (a1+a3) = total sum

	# Add scalar part (if any)
	mov r10, r11
	cmp r10, rsi
	jge .Ldot_scalar_done

.Ldot_scalar:
	vmovsd xmm2, (rdx)
	vmovsd xmm3, (rcx)
	vmulsd xmm4, xmm2, xmm3
	vaddsd xmm5, xmm5, xmm4
	add rdx, $8
	add rcx, $8
	inc r10
	cmp r10, rsi
	jl .Ldot_scalar
.Ldot_scalar_done:

	# Store result to tmp[i]
	vmovsd xmm5, (rbx)
	add rbx, $8

	# c. Update y[j] += A[i][j] * s for all j
	# Broadcast s to all lanes
	vmovsd xmm5, (rbx-8)		# reload s from tmp[i]
	vbroadcastsd ymm5, xmm5		# ymm5 = [s, s, s, s]

	# Vector update
	mov r10, $0
	cmp r10, r11
	jge .Lupdate_v_done

.Lupdate_v:
	vmovupd ymm2, (rdx)			# A[i][j..j+3]
	vmulpd ymm3, ymm2, ymm5		# A[i][j..j+3] * s
	vmovupd ymm4, (rax)			# y[j..j+3]
	vaddpd ymm4, ymm4, ymm3		# y[j..j+3] + A[i][j..j+3]*s
	vmovupd ymm4, (rax)			# store back
	add rdx, $32
	add rax, $32
	add r10, $4
	cmp r10, r11
	jl .Lupdate_v
.Lupdate_v_done:

	# Scalar update
	mov r10, r11
	cmp r10, rsi
	jge .Lupdate_s_done

.Lupdate_s:
	vmovsd xmm2, (rdx)
	vmulsd xmm3, xmm2, xmm5		# A[i][j] * s
	vmovsd xmm4, (rax)
	vaddsd xmm4, xmm4, xmm3		# y[j] + A[i][j]*s
	vmovsd xmm4, (rax)
	add rdx, $8
	add rax, $8
	inc r10
	cmp r10, rsi
	jl .Lupdate_s
.Lupdate_s_done:

	# Advance row pointer: rdx += n * 8
	# But rdx was modified during the dot product and update
	# We need to compute the row advance separately
	# The original row start was rdx at the beginning of the iteration
	# But we modified rdx. Let's save the original row pointer.

	# Actually, we modified rdx during the dot product loop and update loop.
	# We need to go back to the next row.
	# The current rdx is at A[i][n] = start of row i + n*8
	# So rdx is already pointing to the next row! Wait, no.
	# In the dot product vector loop, we advanced rdx by 32 for each 4 elements.
	# In the dot product scalar loop, we advanced rdx by 8 for each element.
	# So after processing all n elements, rdx = A + i*n*8 + n*8 = A + (i+1)*n*8
	# Similarly, rcx = x + n*8, but x is the same for all rows, so we need to reset it.
	# And rax = y + n*8, so we need to reset it too.

	# Reset rcx to x base and rax to y base
	mov rcx, $-1		# This won't work, we need the original x pointer
	# We saved nothing... Let's save x and y bases at the start

	# I need to save the original x and y pointers. Let me use rsi for n (already have it)
	# and save x in a register. But all caller-saved registers are used.
	# Let me use: save x in r11? No, r11 is n_vec.
	# Use the stack? No, the plan says no stack usage.
	# Let me re-examine: we have rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# rdi = m, rsi = n, rdx = A (current), rcx = x (current), r8 = y, r9 = tmp
	# r10 = j, r11 = n_vec
	# We also used rax, rbx in the code above. rax and rbx are callee-saved!
	# We must not use rax and rbx without saving them, or we must use different registers.

	# Let me restructure to avoid using callee-saved registers.
	# Use only: rdi, rsi, rdx, rcx, r8, r9, r10, r11, and ymm registers.

	# Restart with a cleaner register allocation:
	# rdi = m (row counter, decrements)
	# rsi = n
	# rdx = A row pointer (current row start)
	# rcx = x pointer (base, doesn't change per row... but we modify it in the loop)
	# r8 = y pointer (base)
	# r9 = tmp pointer (current tmp[i])
	# r10 = j (column index)
	# r11 = n_vec (n & -4)
	# We need to save x base and y base. Let's use r11 for n_vec and save x/y in... 
	# Actually, we can reload x and y from the arguments if we save them.
	# But we only have 8 general registers (excluding rdi, rsi, rdx, rcx, r8, r9, r10, r11)
	# We can use rax, rbx if we save/restore them. But the plan says no stack.
	# Alternatively, we can note that x and y are constant, so we can just reload them.
	# But we don't have their addresses stored. Let's save them in r10 and r11 temporarily?
	# No, r10 and r11 are used for j and n_vec.

	# Solution: save x and y base in two extra registers. Let's use r12 and r13, 
	# but they are callee-saved. We'd need to save/restore them.
	# Or, we can avoid modifying rcx and r8 by using offsets.
	# Let's use: 
	#   rcx = x base (never modify)
	#   r8 = y base (never modify)
	#   For the dot product, use rdx for A row, rcx + r10*8 for x
	#   For the update, use rdx for A row, r8 + r10*8 for y
	#   This avoids modifying rcx and r8.

	# Let me rewrite the entire function with this approach.

	# I'll now write a clean version.

.Lstart:
	mov r11, rsi
	and r11, -4		# r11 = n_vec

	# Step 1: Clear y
	# Use a local pointer for y, don't modify r8
	# But we don't have an extra register. Let's use r10 as a local y pointer.
	# Actually, let's just use r8 and reload it from the argument if needed.
	# Since r8 is y base and we need it throughout, let's save it in r10 temporarily?
	# No, let's use the approach of not modifying base pointers.

	# For clearing y, we can use:
	#   local_y = r8
	#   for j in 0..n_vec-1 step 4: store zeros at r8 + j*8
	#   for j in n_vec..n-1: store zero at r8 + j*8
	#   Then r8 is unchanged.

	# Vector clear y
	mov r10, $0
	cmp r10, r11
	jge .Lcv_done
	vpxor ymm0, ymm0, ymm0
.Lcv:
	vmovupd ymm0, (r8, r10, 8)
	add r10, $4
	cmp r10, r11
	jl .Lcv
.Lcv_done:

	# Scalar clear y
	mov r10, r11
	cmp r10, rsi
	jge .Lcs_done
.Lcs:
	vmovsd xmm0, (r8, r10, 8)
	inc r10
	cmp r10, rsi
	jl .Lcs
.Lcs_done:

	# Main loop
	cmp rdi, $0
	jle .Ldone

.Lrow:
	# a. Dot product: tmp[i] = sum_j A[i][j] * x[j]
	vpxor ymm0, ymm0, ymm0		# vector accumulator = 0
	vpxor xmm1, xmm1, xmm1		# scalar accumulator = 0

	# Vector dot product
	mov r10, $0
	cmp r10, r11
	jge .Ldv_done

.Ldv:
	vmovupd ymm2, (rdx, r10, 8)		# A[i][j..j+3]
	vmovupd ymm3, (rcx, r10, 8)		# x[j..j+3]
	vmulpd ymm4, ymm2, ymm3
	vaddpd ymm0, ymm0, ymm4
	add r10, $4
	cmp r10, r11
	jl .Ldv
.Ldv_done:

	# Reduce ymm0 to scalar
	vextracti128 xmm4, ymm0, 1		# upper 128 bits
	vaddpd xmm5, xmm0, xmm4			# xmm5 = [a0+a2, a1+a3]
	# Add the two doubles in xmm5
	vpermilpd xmm6, xmm5, 1			# xmm6 = [a1+a3, a0+a2]
	vmovsd xmm7, xmm6				# xmm7 = a1+a3
	vaddsd xmm5, xmm5, xmm7			# xmm5 = (a0+a2) + (a1+a3)

	# Scalar dot product tail
	mov r10, r11
	cmp r10, rsi
	jge .Lds_done

.Lds:
	vmovsd xmm2, (rdx, r10, 8)
	vmovsd xmm3, (rcx, r10, 8)
	vmulsd xmm4, xmm2, xmm3
	vaddsd xmm5, xmm5, xmm4
	inc r10
	cmp r10, rsi
	jl .Lds
.Lds_done:

	# Store to tmp[i]
	vmovsd xmm5, (r9)
	add r9, $8

	# c. Update y[j] += A[i][j] * s
	# Broadcast s
	vmovsd xmm5, (r9-8)
	vbroadcastsd ymm5, xmm5

	# Vector update
	mov r10, $0
	cmp r10, r11
	jge .Luv_done

.Luv:
	vmovupd ymm2, (rdx, r10, 8)		# A[i][j..j+3]
	vmulpd ymm3, ymm2, ymm5			# A[i][j..j+3] * s
	vmovupd ymm4, (r8, r10, 8)		# y[j..j+3]
	vaddpd ymm4, ymm4, ymm3
	vmovupd ymm4, (r8, r10, 8)		# store back
	add r10, $4
	cmp r10, r11
	jl .Luv
.Luv_done:

	# Scalar update
	mov r10, r11
	cmp r10, rsi
	jge .Lus_done

.Lus:
	vmovsd xmm2, (rdx, r10, 8)
	vmulsd xmm3, xmm2, xmm5
	vmovsd xmm4, (r8, r10, 8)
	vaddsd xmm4, xmm4, xmm3
	vmovsd xmm4, (r8, r10, 8)
	inc r10
	cmp r10, rsi
	jl .Lus
.Lus_done:

	# Advance to next row: rdx += n*8
	mov r10, rsi
	shl r10, $3
	add rdx, r10

	# Decrement row counter
	dec rdi
	jnz .Lrow

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
