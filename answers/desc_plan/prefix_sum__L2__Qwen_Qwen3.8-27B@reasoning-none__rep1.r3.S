	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%rbx
	movq	%rdi, %rbx          # rbx = n (callee-saved)
	movq	%rsi, %rcx          # rcx = pointer to a
	movq	%rdx, %rdx          # rdx = pointer to out (already correct)
	movq	$0, %r8             # r8 = running total T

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
	vpaddq	%xmm4, %xmm3            # xmm3 = [a0+a1, a0]
	vpshufd	$0x0132, %xmm3, %xmm3  # xmm3 = [a0, a0+a1] = P_lo

	# --- 2-element inclusive scan of [a2, a3] -> P_hi = [a2, a2+a3] in xmm5 ---
	vmovdqa	%xmm2, %xmm5
	vpshufd	$0x0132, %xmm2, %xmm6  # xmm6 = [a3, a2]
	vpaddq	%xmm6, %xmm5            # xmm5 = [a2+a3, a2]
	vpshufd	$0x0132, %xmm5, %xmm5  # xmm5 = [a2, a2+a3] = P_hi

	# --- Extract sums for T update ---
	# Lane 1 of xmm3 is a0+a1
	vextracti128	%xmm7, %xmm3, 1    # xmm7 = [a0+a1, a0+a1]
	vmovq	%xmm7, %r9              # r9 = T_A = a0+a1
	# Lane 1 of xmm5 is a2+a3
	vextracti128	%xmm7, %xmm5, 1    # xmm7 = [a2+a3, a2+a3]
	vmovq	%xmm7, %r10             # r10 = S_B = a2+a3

	# --- Update T: Old_T -> New_T = Old_T + T_A + S_B ---
	movq	%r8, %r11                 # r11 = Old_T (for S_lo broadcast)
	addq	%r9, %r8                  # r8 = Old_T + T_A
	addq	%r10, %r8                 # r8 = New_T
	addq	%r11, %r9                 # r9 = Old_T + T_A (for S_hi broadcast)

	# --- S_lo = P_lo (xmm3) + Old_T (r11) ---
	vpbroadcastq	%xmm7, %r11       # xmm7 = [Old_T, Old_T]
	vpaddq	%xmm7, %xmm3            # xmm3 = P_lo + Old_T = S_lo
	vmovdqu	%xmm3, (%rdx)          # store S_lo

	# --- S_hi = P_hi (xmm5) + (Old_T + T_A) (r9) ---
	vpbroadcastq	%xmm7, %r9        # xmm7 = [Old_T+T_A, Old_T+T_A]
	vpaddq	%xmm7, %xmm5            # xmm5 = P_hi + (Old_T+T_A) = S_hi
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
