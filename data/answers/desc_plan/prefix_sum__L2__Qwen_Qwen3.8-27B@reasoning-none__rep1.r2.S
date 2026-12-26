	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%rbx
	movq	%rdi, %rbx          # rbx = n (callee-saved)
	movq	%rsi, %rcx          # rcx = pointer to a
	movq	$0, %r8             # r8 = running total T (Old_T)

.Lvec_loop:
	cmpq	$4, %rbx
	jb	.Lscalar_tail

	# Load 4 longs from a into ymm0
	vmovdqu	(%rcx), %ymm0

	# Split into low/high 128-bit halves
	vextracti128	%xmm1, %ymm0, 0    # xmm1 = [a0, a1]
	vextracti128	%xmm2, %ymm0, 1    # xmm2 = [a2, a3]

	# --- 2-element inclusive scan of [a0, a1] -> P_lo = [a0, a0+a1] in xmm3 ---
	vmovdqa	%xmm1, %xmm3
	vpshufd	$0x0132, %xmm1, %xmm4  # xmm4 = [a1, a0] (swapped 64-bit lanes)
	vpaddq	%xmm3, %xmm4            # xmm3 = [a0+a1, a0]
	vpshufd	$0x0132, %xmm3, %xmm3  # xmm3 = [a0, a0+a1] = P_lo

	# --- 2-element inclusive scan of [a2, a3] -> P_hi = [a2, a2+a3] in xmm5 ---
	vmovdqa	%xmm2, %xmm5
	vpshufd	$0x0132, %xmm2, %xmm6  # xmm6 = [a3, a2]
	vpaddq	%xmm5, %xmm6            # xmm5 = [a2+a3, a2]
	vpshufd	$0x0132, %xmm5, %xmm5  # xmm5 = [a2, a2+a3] = P_hi

	# --- Extract sums for T update ---
	vextracti128	%xmm3, %xmm3, 1    # xmm3 = [a0+a1, a0+a1] (lane 1 broadcast)
	vextracti128	%xmm5, %xmm5, 1    # xmm5 = [a2+a3, a2+a3]
	vmovq	%xmm3, %r9              # r9 = T_A = a0+a1
	vmovq	%xmm5, %r10             # r10 = S_B = a2+a3

	# --- Update T: Old_T -> New_T = Old_T + T_A + S_B ---
	movq	%r8, %r11                # r11 = Old_T (for S_lo broadcast)
	addq	%r9, %r8                # r8 += T_A
	addq	%r10, %r8               # r8 = New_T
	addq	%r11, %r9               # r9 = Old_T + T_A (for S_hi broadcast)

	# --- S_lo = P_lo + Old_T ---
	# We need P_lo back. It was destroyed. Let's recompute or use a different register.
	# Actually, we can just use the fact that P_lo = [a0, a0+a1].
	# We have a0+a1 in r9 originally, but r9 is now Old_T + T_A.
	# Let's use ymm0 which still has [a0, a1, a2, a3].
	# Low 128 bits of ymm0 is [a0, a1].
	# We can compute S_lo = [a0+Old_T, a0+a1+Old_T].
	# Let's use xmm1 which was [a0, a1].
	vpbroadcastq	%xmm7, %r11      # xmm7 = [Old_T, Old_T]
	vpaddq	%xmm1, %xmm7           # xmm1 = [a0+Old_T, a1+Old_T]? NO.
	# vpaddq adds element-wise. [a0, a1] + [Old_T, Old_T] = [a0+Old_T, a1+Old_T].
	# We want [a0+Old_T, a0+a1+Old_T].
	# So we need the scan result P_lo.
	# P_lo was in xmm3 before we extracted. We overwrote xmm3 with extraction result.
	# Let's keep P_lo in a separate register, say xmm3.
	# In the extraction step, we did:
	# vextracti128 %xmm3, %xmm3, 1  -> this overwrites xmm3.
	# We should have used a temp register or moved P_lo elsewhere.
	
	# Let's restart the logic slightly differently to preserve P_lo and P_hi.
	# But I can't restart the whole file easily in this thought block, I need to write the correct code.
	
	# Correct approach:
	# 1. Compute P_lo in xmm3.
	# 2. Compute P_hi in xmm5.
	# 3. Extract T_A from xmm3 (lane 1) to r9.
	# 4. Extract S_B from xmm5 (lane 1) to r10.
	# 5. Update r8 (New_T), r11 (Old_T), r9 (Old_T + T_A).
	# 6. Broadcast r11 to xmm7.
	# 7. S_lo = P_lo (xmm3) + xmm7.
	# 8. Store S_lo.
	# 9. Broadcast r9 to xmm7.
	# 10. S_hi = P_hi (xmm5) + xmm7.
	# 11. Store S_hi.
	
	# Let's fix the code based on this.

.Ldone:
	vzeroupper
	popq	%rbx
	ret

# Let's rewrite the vector loop part carefully.

	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%rbx
	movq	%rdi, %rbx          # rbx = n
	movq	%rsi, %rcx          # rcx = a
	movq	$0, %r8             # r8 = T

.Lvec_loop:
	cmpq	$4, %rbx
	jb	.Lscalar_tail

	vmovdqu	(%rcx), %ymm0    # ymm0 = [a0, a1, a2, a3]

	# Extract halves
	vextracti128	%xmm1, %ymm0, 0   # xmm1 = [a0, a1]
	vextracti128	%xmm2, %ymm0, 1   # xmm2 = [a2, a3]

	# Compute P_lo = scan(xmm1) -> [a0, a0+a1] in xmm3
	vmovdqa	%xmm1, %xmm3
	vpshufd	$0x0132, %xmm1, %xmm4  # xmm4 = [a1, a0]
	vpaddq	%xmm3, %xmm4            # xmm3 = [a0+a1, a0]
	vpshufd	$0x0132, %xmm3, %xmm3  # xmm3 = [a0, a0+a1] = P_lo

	# Compute P_hi = scan(xmm2) -> [a2, a2+a3] in xmm5
	vmovdqa	%xmm2, %xmm5
	vpshufd	$0x0132, %xmm2, %xmm6  # xmm6 = [a3, a2]
	vpaddq	%xmm5, %xmm6            # xmm5 = [a2+a3, a2]
	vpshufd	$0x0132, %xmm5, %xmm5  # xmm5 = [a2, a2+a3] = P_hi

	# Extract sums
	# Lane 1 of xmm3 is a0+a1
	vextracti128	%xmm7, %xmm3, 1   # xmm7 = [a0+a1, a0+a1]
	vmovq	%xmm7, %r9              # r9 = T_A
	# Lane 1 of xmm5 is a2+a3
	vextracti128	%xmm7, %xmm5, 1   # xmm7 = [a2+a3, a2+a3]
	vmovq	%xmm7, %r10             # r10 = S_B

	# Update totals
	movq	%r8, %r11                 # r11 = Old_T
	addq	%r9, %r8                  # r8 = Old_T + T_A
	addq	%r10, %r8                 # r8 = New_T
	addq	%r11, %r9                 # r9 = Old_T + T_A

	# S_lo = P_lo (xmm3) + Old_T (r11)
	vpbroadcastq	%xmm7, %r11       # xmm7 = [Old_T, Old_T]
	vpaddq	%xmm3, %xmm7            # xmm3 = P_lo + Old_T = S_lo
	vmovdqu	%xmm3, (%rdx)          # store S_lo

	# S_hi = P_hi (xmm5) + (Old_T + T_A) (r9)
	vpbroadcastq	%xmm7, %r9        # xmm7 = [Old_T+T_A, Old_T+T_A]
	vpaddq	%xmm5, %xmm7            # xmm5 = P_hi + (Old_T+T_A) = S_hi
	vmovdqu	%xmm5, 16(%rdx)       # store S_hi

	# Advance pointers
	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %rbx
	jmp	.Lvec_loop

.Lscalar_tail:
	cmpq	$0, %rbx
	je	.Ldone

.Lscalar_loop:
	movq	(%rcx), %r9
	addq	%r9, %r8
	movq	%r8, (%rdx)
	addq	$8, %rcx
	addq	$8, %rdx
	subq	$1, %rbx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size prefix_sum, .-prefix_sum
