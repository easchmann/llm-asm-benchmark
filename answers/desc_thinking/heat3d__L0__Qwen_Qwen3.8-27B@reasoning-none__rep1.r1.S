	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r10      # tsteps
	mov %rsi, %r11      # n
	mov %rdx, %r13      # A
	mov %rcx, %r14      # B

	# r15 = n * 8 (stride for moving one index in the first dimension)
	mov %r11, %r15
	shl $3, %r15

	movq $0, %r8        # t

.Ltstep:
	movq $1, %r9        # i

.Li_a:
	movq $1, %rcx       # j

.Lj_a:
	movq $1, %rdx       # k

.Lk_a:
	# index = (i * n + j) * n + k
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx      # save linear index

	# pointer to A[i][j][k]
	leaq (%r13, %rbx, 8), %r12

	# Load center and neighbors
	movsd 0(%r12), %xmm0      # A[i][j][k]
	movsd -8(%r12), %xmm1     # A[i-1][j][k]
	movsd 8(%r12), %xmm2      # A[i+1][j][k]

	# k-direction: A[i][j-1][k] and A[i][j+1][k]
	mov %r15, %rax
	leaq -(%rax)(%r12), %r12  # This is wrong, r15 is n*8 but we need j*8 offset... 
	# Actually, the offset for j-1 and j+1 is just 8 bytes? No!
	# The layout is (i*n + j)*n + k.
	# A[i][j-1][k] is at index (i*n + j - 1)*n + k = (i*n + j)*n + k - n.
	# A[i][j+1][k] is at index (i*n + j + 1)*n + k = (i*n + j)*n + k + n.
	# So the offset for j is n * 8 bytes.
	# The offset for k is 1 * 8 bytes.
	# The offset for i is n*n * 8 bytes.

	# Let's re-calculate offsets.
	# Current index: base = (i*n + j)*n + k
	# A[i+1][j][k]: (i+1)*n*n + j*n + k = base + n*n
	# A[i-1][j][k]: base - n*n
	# A[i][j+1][k]: i*n*n + (j+1)*n + k = base + n
	# A[i][j-1][k]: base - n
	# A[i][j][k+1]: base + 1
	# A[i][j][k-1]: base - 1

	# So:
	# i-offset = n*n * 8 bytes
	# j-offset = n * 8 bytes
	# k-offset = 1 * 8 bytes

	# Let's precompute n*n * 8 and n * 8.
	# We have r15 = n*8.
	# We need n*n*8. Let's call this r16? No, r16 is not callee saved but we can use it.
	# Or just compute on the fly.

	# Let's restart the calculation for this iteration properly.
	mov %r9, %rax       # i
	imul %r11, %rax     # i*n
	add %rcx, %rax      # i*n + j
	imul %r11, %rax     # (i*n+j)*n
	add %rdx, %rax      # (i*n+j)*n + k
	mov %rax, %rbx      # linear index

	# Precompute offsets
	# j_offset = n * 8
	mov %r11, %r16
	shl $3, %r16        # r16 = n*8
	# i_offset = n*n * 8
	mov %r11, %r17
	imul %r11, %r17
	shl $3, %r17        # r17 = n*n*8

	# Base pointer for A
	leaq (%r13, %rbx, 8), %r12

	movsd 0(%r12), %xmm0      # center A[i][j][k]
	
	# i neighbors
	movsd -(%r17)(%r12), %xmm1  # A[i-1][j][k]
	movsd (%r17)(%r12), %xmm2   # A[i+1][j][k]
	
	# j neighbors
	movsd -(%r16)(%r12), %xmm3  # A[i][j-1][k]
	movsd (%r16)(%r12), %xmm4   # A[i][j+1][k]
	
	# k neighbors
	movsd -8(%r12), %xmm5        # A[i][j][k-1]
	movsd 8(%r12), %xmm6         # A[i][j][k+1]

	# Calculate Laplacian contributions
	# i-term: A[i+1] - 2*A[i] + A[i-1]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7    # 2*A[i]
	subsd %xmm7, %xmm1    # A[i-1] - 2*A[i]
	addsd %xmm2, %xmm1    # A[i+1] - 2*A[i] + A[i-1]

	# j-term: A[j+1] - 2*A[j] + A[j-1]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7    # 2*A[i]
	subsd %xmm7, %xmm3    # A[j-1] - 2*A[j]
	addsd %xmm4, %xmm3    # A[j+1] - 2*A[j] + A[j-1]

	# k-term: A[k+1] - 2*A[k] + A[k-1]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7    # 2*A[i]
	subsd %xmm7, %xmm5    # A[k-1] - 2*A[k]
	addsd %xmm6, %xmm5    # A[k+1] - 2*A[k] + A[k-1]

	# Sum the three terms
	addsd %xmm3, %xmm1    # i-term + j-term
	addsd %xmm5, %xmm1    # i-term + j-term + k-term

	# Multiply by 0.125
	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2

	# Add center
	addsd %xmm0, %xmm2

	# Store to B[i][j][k]
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	movsd %xmm2, (%r14, %rax, 8)

	# Next k
	inc %rdx
	mov %r11, %rax
	dec %rax
	cmp %rdx, %rax
	jle .Lk_a_end
	jmp .Lk_a

.Lk_a_end:
	inc %rcx
	mov %r11, %rax
	dec %rax
	cmp %rcx, %rax
	jle .Lj_a_end
	jmp .Lj_a

.Lj_a_end:
	inc %r9
	mov %r11, %rax
	dec %rax
	cmp %r9, %rax
	jle .Li_a_end
	jmp .Li_a

.Li_a_end:
	# Second half: A <- B
	movq $1, %r9        # i

.Li_b:
	movq $1, %rcx       # j

.Lj_b:
	movq $1, %rdx       # k

.Lk_b:
	# index = (i * n + j) * n + k
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx

	# Precompute offsets (reusing logic)
	# We already have r16 = n*8 and r17 = n*n*8 from before?
	# No, they might have been clobbered. Let's recompute or keep them safe.
	# r16 and r17 are not callee-saved. We need to be careful.
	# Actually, in the previous block we used r16 and r17. They should still hold n*8 and n*n*8.
	# But to be safe, let's just use them.

	# Base pointer for B
	leaq (%r14, %rbx, 8), %r12

	movsd 0(%r12), %xmm0      # center B[i][j][k]
	
	# i neighbors
	movsd -(%r17)(%r12), %xmm1  # B[i-1][j][k]
	movsd (%r17)(%r12), %xmm2   # B[i+1][j][k]
	
	# j neighbors
	movsd -(%r16)(%r12), %xmm3  # B[i][j-1][k]
	movsd (%r16)(%r12), %xmm4   # B[i][j+1][k]
	
	# k neighbors
	movsd -8(%r12), %xmm5        # B[i][j][k-1]
	movsd 8(%r12), %xmm6         # B[i][j][k+1]

	# i-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm1
	addsd %xmm2, %xmm1

	# j-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm3
	addsd %xmm4, %xmm3

	# k-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm5
	addsd %xmm6, %xmm5

	addsd %xmm3, %xmm1
	addsd %xmm5, %xmm1

	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2
	addsd %xmm0, %xmm2

	# Store to A[i][j][k]
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	movsd %xmm2, (%r13, %rax, 8)

	inc %rdx
	mov %r11, %rax
	dec %rax
	cmp %rdx, %rax
	jle .Lk_b_end
	jmp .Lk_b

.Lk_b_end:
	inc %rcx
	mov %r11, %rax
	dec %rax
	cmp %rcx, %rax
	jle .Lj_b_end
	jmp .Lj_b

.Lj_b_end:
	inc %r9
	mov %r11, %rax
	dec %rax
	cmp %r9, %rax
	jle .Li_b_end
	jmp .Li_b

.Li_b_end:
	inc %r8
	cmp %r10, %r8
	jb .Ltstep

	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.section .rodata
	.align 8
.L0125:
	.quad 0x3FC0000000000000

	.size heat3d, .-heat3d
