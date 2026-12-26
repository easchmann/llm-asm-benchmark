	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%rbx
	movq	%rdi, %rbx          # rbx = n (callee-saved)
	movq	%rsi, %rcx          # rcx = pointer to a
	movq	%rdx, %rdx          # rdx = pointer to out
	movq	$0, %r8             # r8 = running total T (Old_T)

.Lvec_loop:
	cmpq	$4, %rbx
	jb	.Lscalar_tail

	# Load 4 longs from a into ymm0
	vmovdqu	%ymm0, (%rcx)

	# Split into low/high 128-bit halves
	vextracti128	%xmm1, %ymm0, 0    # xmm1 = [a0, a1]
	vextracti128	%xmm2, %ymm0, 1    # xmm2 = [a2, a3]

	# --- 2-element inclusive scan of [a0, a1] -> P_lo = [a0, a0+a1] in xmm3 ---
	vmovdqa	%xmm3, %xmm1
	vpshufd	$xmm4, %xmm1, $0x0132  # xmm4 = [a1, a0] (swapped 64-bit lanes)
	vpaddq	%xmm3, %xmm3, %xmm4     # xmm3 = [a0+a1, a0]
	vpshufd	%xmm3, %xmm3, $0x0132  # xmm3 = [a0, a0+a1] = P_lo

	# --- 2-element inclusive scan of [a2, a3] -> P_hi = [a2, a2+a3] in xmm5 ---
	vmovdqa	%xmm5, %xmm2
	vpshufd	$xmm6, %xmm2, $0x0132  # xmm6 = [a3, a2]
	vpaddq	%xmm5, %xmm5, %xmm6     # xmm5 = [a2+a3, a2]
	vpshufd	%xmm5, %xmm5, $0x0132  # xmm5 = [a2, a2+a3] = P_hi

	# --- Extract sums for T update ---
	vmovq	%r9, %xmm3           # r9 = lane 1 of P_lo = a0+a1 = T_A
	vmovq	%r10, %xmm5          # r10 = lane 1 of P_hi = a2+a3 = S_B

	# --- Update T: Old_T -> New_T = Old_T + T_A + S_B ---
	movq	%r8, %r11            # r11 = Old_T (for S_lo broadcast)
	addq	%r9, %r8            # r8 += T_A
	addq	%r10, %r8           # r8 = New_T
	addq	%r11, %r9           # r9 = Old_T + T_A (for S_hi broadcast)

	# --- S_lo = P_lo + Old_T ---
	vpbroadcastq	%ymm7, %r11    # ymm7 = [Old_T, Old_T, Old_T, Old_T]
	vpaddq	%ymm7, %ymm7, %xmm3  # ymm7 = P_lo + Old_T (low 128 bits)
	vmovdqu	%ymm7, (%rdx)       # store low 128 bits (only low 2 elements valid, but store 4)

	# Wait, vpaddq with xmm operand in AVX is tricky. Let me re-verify.
	# In AT&T syntax, vpaddq %xmm3, %xmm7 would be 3 operands.
	# But I want to add a scalar broadcast to an xmm.
	# Let's use xmm registers for the add to be safe, or ensure correct syntax.
	# Actually, S_lo is only 128 bits (2 elements). S_hi is 128 bits (2 elements).
	# We can do:
	#   vpbroadcastq %xmm_bc, %r11
	#   vpaddq %xmm_bc, %xmm3  -> result in xmm3? No, vpaddq dest, src1, src2?
	#   AT&T: vpaddq %src1, %src2, %dest ? No, vpaddq %src2, %src1, %dest?
	#   Standard: vpaddq %ymm3, %ymm7 -> ymm3 = ymm3 + ymm7 (2 operands, in-place)
	#   3-operand: vpaddq %src1, %src2, %dest -> dest = src1 + src2
    
	# Let's redo the add part properly.
	
	# S_lo = P_lo (xmm3) + Old_T (r11)
	vpbroadcastq	%xmm7, %r11    # xmm7 = [Old_T, Old_T]
	vpaddq	%xmm3, %xmm3, %xmm7  # xmm3 = P_lo + Old_T = S_lo
	vmovdqu	%xmm3, (%rdx)       # store S_lo

	# S_hi = P_hi (xmm5) + (Old_T + T_A) (r9)
	vpbroadcastq	%xmm7, %r9     # xmm7 = [Old_T+T_A, Old_T+T_A]
	vpaddq	%xmm5, %xmm5, %xmm7  # xmm5 = P_hi + (Old_T+T_A) = S_hi
	vmovdqu	%xmm5, 16(%rdx)    # store S_hi

	# --- Advance pointers ---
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
