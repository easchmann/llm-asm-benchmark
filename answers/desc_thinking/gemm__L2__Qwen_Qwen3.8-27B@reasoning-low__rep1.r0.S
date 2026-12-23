	.text
	.align 16
	.globl gemm

gemm:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12   # r12 = ni
	mov %rsi, %r13   # r13 = nj
	mov %rdx, %r14   # r14 = nk
	# rcx = C, r8 = A, r9 = B
	# xmm0 = alpha, xmm1 = beta

	xor %eax, %eax           # i = 0
.Li_loop:
	# r15 = &A[i][0] = A + i * nk * 8
	imul %r14, %rax, %r15
	lea (%r8, %r15, 8), %r15

	# rbx = &C[i][0] = C + i * nj * 8
	imul %r13, %rax, %rbx
	lea (%rcx, %rbx, 8), %rbx

	xor %r10d, %r10d         # j = 0
.Lj_loop:
	cmp %r10, %r13
	jge .Lj_done
	lea 1(%r10), %r11
	cmp %r13, %r11
	jge .Lj_tail

	# --- Process 2 j-values: j and j+1 ---
	xorpd %xmm2, %xmm2
	lea (%r9, %r10, 8), %rdi   # rdi = &B[0][j]

	xor %r11d, %r11d           # k = 0
.Lk_loop_2:
	cmp %r14, %r11
	jae .Lk_done_2

	movsd (%r15, %r11, 8), %xmm3   # a = A[i][k]
	unpcklpd %xmm3, %xmm3           # [a, a]
	movupd (%rdi), %xmm4            # [B[k][j], B[k][j+1]]
	mulpd %xmm3, %xmm4              # [a*B[k][j], a*B[k][j+1]]
	addpd %xmm4, %xmm2              # acc += ...

	lea (%rdi, %r13, 8), %rdi       # advance B row pointer
	inc %r11
	jmp .Lk_loop_2
.Lk_done_2:

	# C[i][j..j+1] = alpha * acc + beta * C[i][j..j+1]
	lea (%rbx, %r10, 8), %r11
	movupd (%r11), %xmm3
	mulpd %xmm0, %xmm2
	mulpd %xmm1, %xmm3
	addpd %xmm3, %xmm2
	movupd %xmm2, (%r11)

	add $2, %r10d
	jmp .Lj_loop

.Lj_tail:
	# Process single j (odd nj)
	xorpd %xmm2, %xmm2
	lea (%r9, %r10, 8), %rdi

	xor %r11d, %r11d
.Lk_loop_1:
	cmp %r14, %r11
	jae .Lk_done_1

	movsd (%r15, %r11, 8), %xmm3
	movsd (%rdi), %xmm4
	mulsd %xmm3, %xmm4
	addsd %xmm4, %xmm2

	lea (%rdi, %r13, 8), %rdi
	inc %r11
	jmp .Lk_loop_1
.Lk_done_1:

	lea (%rbx, %r10, 8), %r11
	movsd (%r11), %xmm3
	mulsd %xmm0, %xmm2
	mulsd %xmm1, %xmm3
	addsd %xmm3, %xmm2
	movsd %xmm2, (%r11)

.Lj_done:
	inc %rax
	cmp %rax, %r12
	jl .Li_loop

	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size gemm, .-gemm
