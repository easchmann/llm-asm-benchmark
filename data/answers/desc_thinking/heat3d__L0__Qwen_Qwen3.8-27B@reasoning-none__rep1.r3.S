	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r16
	push %r17

	# Save arguments
	mov %rdi, %r10      # tsteps
	mov %rsi, %r11      # n
	mov %rdx, %r13      # A
	mov %rcx, %r14      # B

	# Precompute strides in bytes
	# j_stride = n * 8
	mov %r11, %r15
	shl $3, %r15         # r15 = n*8

	# i_stride = n*n * 8
	mov %r11, %r16
	imul %r11, %r16
	shl $3, %r16         # r16 = n*n*8

	movq $0, %r8         # t

.Ltstep:
	movq $1, %r9         # i

.Li_a:
	movq $1, %rcx        # j

.Lj_a:
	movq $1, %rdx        # k

.Lk_a:
	# Compute linear index: (i*n + j)*n + k
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx       # rbx = linear index

	# Pointer to A[i][j][k]
	leaq (%r13, %rbx, 8), %r12

	# Load center and neighbors
	movsd 0(%r12), %xmm0          # A[i][j][k]

	# i neighbors: offset by i_stride
	movsd -(%r16)(%r12), %xmm1    # A[i-1][j][k]
	movsd (%r16)(%r12), %xmm2     # A[i+1][j][k]

	# j neighbors: offset by j_stride
	movsd -(%r15)(%r12), %xmm3    # A[i][j-1][k]
	movsd (%r15)(%r12), %xmm4     # A[i][j+1][k]

	# k neighbors: offset by 8
	movsd -8(%r12), %xmm5          # A[i][j][k-1]
	movsd 8(%r12), %xmm6           # A[i][j][k+1]

	# i-term: A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*A[i][j][k]
	subsd %xmm7, %xmm1             # A[i-1][j][k] - 2*A[i][j][k]
	addsd %xmm2, %xmm1             # A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]

	# j-term: A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*A[i][j][k]
	subsd %xmm7, %xmm3             # A[i][j-1][k] - 2*A[i][j][k]
	addsd %xmm4, %xmm3             # A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]

	# k-term: A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*A[i][j][k]
	subsd %xmm7, %xmm5             # A[i][j][k-1] - 2*A[i][j][k]
	addsd %xmm6, %xmm5             # A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]

	# Sum all three terms
	addsd %xmm3, %xmm1
	addsd %xmm5, %xmm1

	# Multiply by 0.125
	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2

	# Add center
	addsd %xmm0, %xmm2

	# Store to B[i][j][k]
	movsd %xmm2, (%r14, %rbx, 8)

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
	movq $1, %r9         # i

.Li_b:
	movq $1, %rcx        # j

.Lj_b:
	movq $1, %rdx        # k

.Lk_b:
	# Compute linear index: (i*n + j)*n + k
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx       # rbx = linear index

	# Pointer to B[i][j][k]
	leaq (%r14, %rbx, 8), %r12

	# Load center and neighbors
	movsd 0(%r12), %xmm0          # B[i][j][k]

	# i neighbors: offset by i_stride
	movsd -(%r16)(%r12), %xmm1    # B[i-1][j][k]
	movsd (%r16)(%r12), %xmm2     # B[i+1][j][k]

	# j neighbors: offset by j_stride
	movsd -(%r15)(%r12), %xmm3    # B[i][j-1][k]
	movsd (%r15)(%r12), %xmm4     # B[i][j+1][k]

	# k neighbors: offset by 8
	movsd -8(%r12), %xmm5          # B[i][j][k-1]
	movsd 8(%r12), %xmm6           # B[i][j][k+1]

	# i-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*B[i][j][k]
	subsd %xmm7, %xmm1             # B[i-1][j][k] - 2*B[i][j][k]
	addsd %xmm2, %xmm1             # B[i+1][j][k] - 2*B[i][j][k] + B[i-1][j][k]

	# j-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*B[i][j][k]
	subsd %xmm7, %xmm3             # B[i][j-1][k] - 2*B[i][j][k]
	addsd %xmm4, %xmm3             # B[i][j+1][k] - 2*B[i][j][k] + B[i][j-1][k]

	# k-term
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7             # 2*B[i][j][k]
	subsd %xmm7, %xmm5             # B[i][j][k-1] - 2*B[i][j][k]
	addsd %xmm6, %xmm5             # B[i][j][k+1] - 2*B[i][j][k] + B[i][j][k-1]

	# Sum all three terms
	addsd %xmm3, %xmm1
	addsd %xmm5, %xmm1

	# Multiply by 0.125
	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2

	# Add center
	addsd %xmm0, %xmm2

	# Store to A[i][j][k]
	movsd %xmm2, (%r13, %rbx, 8)

	# Next k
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

	pop %r17
	pop %r16
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size heat3d, .-heat3d

	.section .rodata
	.align 8
.L0125:
	.quad 0x3FC0000000000000

	.section .note.GNU-stack, "", @progbits
