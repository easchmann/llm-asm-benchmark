	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	pushq	%rbx
	movq	%rdi, %rbx          # rbx = n
	movq	%rsi, %rcx          # rcx = a
	movq	$0, %r8             # r8 = T (running sum)

.Lvec_loop:
	cmpq	$4, %rbx
	jb	.Lscalar_tail

	# Load 4 longs from a
	vmovdqu	(%rcx), %ymm0

	# Extract low and high 128-bit halves
	vextracti128	$0, %ymm0, %xmm1    # xmm1 = [a0, a1]
	vextracti128	$1, %ymm0, %xmm2    # xmm2 = [a2, a3]

	# --- Compute local prefix for [a0, a1] in xmm1 ---
	# Goal: xmm1 = [a0, a0+a1]
	movdqa	%xmm1, %xmm3
	vpshufd	$0x0132, %xmm1, %xmm4  # xmm4 = [a1, a0]
	vpaddq	%xmm4, %xmm3, %xmm3     # xmm3 = [a0+a1, a0]
	vpshufd	$0x0132, %xmm3, %xmm1  # xmm1 = [a0, a0+a1]
	# xmm1 lane 1 is sum_A

	# --- Compute local prefix for [a2, a3] in xmm2 ---
	# Goal: xmm2 = [a2, a2+a3]
	movdqa	%xmm2, %xmm3
	vpshufd	$0x0132, %xmm2, %xmm4  # xmm4 = [a3, a2]
	vpaddq	%xmm4, %xmm3, %xmm3     # xmm3 = [a2+a3, a2]
	vpshufd	$0x0132, %xmm3, %xmm2  # xmm2 = [a2, a2+a3]

	# --- Adjust high half by adding sum_A ---
	# Extract sum_A (xmm1 lane 1)
	pextrq	$1, %xmm1, %r9          # r9 = sum_A

	# Broadcast sum_A to xmm3
	vpbroadcastq	%r9, %xmm3       # xmm3 = [sum_A, sum_A]
	
	# Add to xmm2
	vpaddq	%xmm3, %xmm2, %xmm2   # xmm2 = [a2+sum_A, a2+a3+sum_A]

	# --- Combine into YMM ---
	# ymm0 = [xmm1, xmm2]
	movdqa	%xmm1, %xmm0           # Put low part into xmm0
	vinserti128	$1, %xmm2, %ymm0  # ymm0 = [local[0], local[1], local[2], local[3]]

	# --- Add Global T ---
	vpbroadcastq	%r8, %ymm3       # ymm3 = [T, T, T, T]
	vpaddq	%ymm3, %ymm0, %ymm0   # ymm0 = [out[0], out[1], out[2], out[3]]

	# --- Store ---
	vmovdqu	%ymm0, (%rdx)

	# --- Update T ---
	# T += local[3]
	vextracti128	$1, %ymm0, %xmm1   # xmm1 = [local[2], local[3]]
	vpshufd	$0x0132, %xmm1, %xmm3  # xmm3 = [local[3], local[2]]
	vmovq	%xmm3, %r9              # r9 = local[3]
	addq	%r9, %r8                 # T += local[3]

	# Advance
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
