	.text
	.globl mvt
	.type mvt, @function
	.size mvt, .-mvt

mvt:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10

	# Save parameters
	mov %rdi, %r12    # r12 = n
	mov %rsi, %r13    # r13 = x1
	mov %rdx, %r14    # r14 = x2
	mov %rcx, %r15    # r15 = y_1
	mov %r8,  %rbx    # rbx = y_2
	mov %r9,  %rdi    # rdi = A

	# =========================================================
	# Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]
	# =========================================================
	xor %rcx, %rcx                  # rcx = i (row index)
.Lp1_outer:
	cmp %rcx, %r12
	jge .Lp1_done

	# rsi = &A[i*n]
	mov %r12, %rax
	imul %rcx, %rax
	lea 8*(%rdi, %rax), %rsi

	# rdx = y_1 base
	mov %r15, %rdx

	# ymm0 = 0.0 (4-lane accumulator)
	vpxor %ymm0, %ymm0, %ymm0

	mov %r12, %r10                  # r10 = remaining elements

.Lp1_inner:
	cmp $4, %r10
	jl  .Lp1_tail
	vmovupd 0(%rsi), %ymm1
	vmovupd 0(%rdx), %ymm2
	vmulpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm1, %ymm0, %ymm0
	add $32, %rsi
	add $32, %rdx
	sub $4, %r10
	jmp .Lp1_inner

.Lp1_tail:
.Lp1_tail_loop:
	test %r10, %r10
	je  .Lp1_sum
	vmovsd 0(%rsi), %xmm3
	vmulsd 0(%rdx), %xmm3, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	add $8, %rsi
	add $8, %rdx
	dec %r10
	jmp .Lp1_tail_loop

.Lp1_sum:
	# Horizontal sum: ymm0 = [d0, d1, d2, d3]
	vextractf128 $1, %ymm0, %xmm1       # xmm1 = [d2, d3]
	vaddpd   %xmm1, %xmm0, %xmm0       # xmm0 = [d0+d2, d1+d3]
	vshufpd  $0x01, %xmm0, %xmm0, %xmm1 # xmm1 = [d1+d3, d0+d2]
	vaddsd   %xmm1, %xmm0, %xmm0       # xmm0 low = d0+d1+d2+d3

	# x1[i] += sum
	mov %rcx, %rax
	lea 8*(%r13, %rax), %rax
	vaddsd (%rax), %xmm0, %xmm0
	vmovsd %xmm0, (%rax)

	inc %rcx
	jmp .Lp1_outer

.Lp1_done:

	# =========================================================
	# Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]
	# Implemented as: for each row j, broadcast y_2[j],
	#   multiply with A row, accumulate into x2.
	# =========================================================
	xor %rcx, %rcx                  # rcx = j (row index)
.Lp2_outer:
	cmp %rcx, %r12
	jge .Lp2_done

	# rax = &y_2[j]
	mov %rcx, %rax
	lea 8*(%rbx, %rax), %rax

	# Broadcast y_2[j] to all 4 lanes
	vbroadcastsd (%rax), %ymm0

	# rsi = &A[j*n]
	mov %r12, %rax
	imul %rcx, %rax
	lea 8*(%rdi, %rax), %rsi

	# rdx = x2 base
	mov %r14, %rdx
	mov %r12, %r10                  # r10 = remaining elements

.Lp2_inner:
	cmp $4, %r10
	jl  .Lp2_tail
	vmovupd 0(%rsi), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd 0(%rdx), %ymm2
	vaddpd  %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, 0(%rdx)
	add $32, %rsi
	add $32, %rdx
	sub $4, %r10
	jmp .Lp2_inner

.Lp2_tail:
.Lp2_tail_loop:
	test %r10, %r10
	je  .Lp2_next
	vmovsd 0(%rsi), %xmm3
	vmulsd %xmm0, %xmm3, %xmm3
	vaddsd 0(%rdx), %xmm3, %xmm3
	vmovsd %xmm3, 0(%rdx)
	add $8, %rsi
	add $8, %rdx
	dec %r10
	jmp .Lp2_tail_loop

.Lp2_next:
	inc %rcx
	jmp .Lp2_outer

.Lp2_done:
	vzeroupper

	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
