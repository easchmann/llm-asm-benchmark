	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%rbx
	subq	$32, %rsp
	movq	%rdi, %rbx          # rbx = n (callee-saved)
	movq	%rsi, %rcx          # rcx = a pointer
	movq	%rdx, %rdx          # rdx = out pointer (unchanged, but be explicit)
	movq	$0, %r8             # r8 = running total T (Old_T)
	vmovap	%ymm0, %ymm0

.Lvec_loop:
	cmpq	$4, %rbx
	jb	.Lscalar_tail

	# Load 4 longs from a
	vmovdqu	%ymm0, (%rcx)

	# Split into low/high 128-bit halves
	vextracti128	%xmm1, %ymm0, 0    # xmm1 = [a0, a1]
	vextracti128	%xmm2, %ymm0, 1    # xmm2 = [a2, a3]

	# --- 2-element inclusive scan of [a0, a1] -> P_lo = [a0, a0+a1] ---
	movdqa	%xmm3, %xmm1
	vpshufd	$xmm4, %xmm1, $0x0132  # [a1, a0]
	vpaddq	%xmm3, %xmm4            # [a0+a1, a0]
	vpshufd	%xmm3, %xmm3, $0x0132  # [a0, a0+a1] = P_lo

	# --- 2-element inclusive scan of [a2, a3] -> P_hi = [a2, a2+a3] ---
	movdqa	%xmm5, %xmm2
	vpshufd	%xmm6, %xmm2, $0x0132  # [a3, a2]
	vpaddq	%xmm5, %xmm6            # [a2+a3, a2]
	vpshufd	%xmm5, %xmm5, $0x0132  # [a2, a2+a3] = P_hi

	# --- Extract sums for T update ---
	movq	%xmm3, %r9            # r9 = a0+a1 = T_A
	movq	%xmm5, %r10          # r10 = a2+a3 = S_B

	# --- Update T: Old_T -> New_T = Old_T + T_A + S_B ---
	movq	%r8, %r11           # r11 = Old_T (for S_lo broadcast)
	addq	%r9, %r8           # r8 += T_A
	addq	%r10, %r8          # r8 = New_T
	addq	%r11, %r9          # r9 = Old_T + T_A (for S_hi broadcast)

	# --- S_lo = P_lo + Old_T ---
	vpbroadcastq	%ymm7, %r11
	vpaddq	%ymm7, %xmm3
	vmovdqu	(%rdx), %xmm7

	# --- S_hi = P_hi + (Old_T + T_A) ---
	vpbroadcastq	%ymm7, %r9
	vpaddq	%ymm7, %xmm5
	vmovdqu	16(%rdx), %xmm7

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
	addq	$32, %rsp
	popq	%rbx
	ret
