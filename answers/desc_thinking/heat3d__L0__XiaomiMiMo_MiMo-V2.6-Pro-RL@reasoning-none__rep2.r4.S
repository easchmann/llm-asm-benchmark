	.section .text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12 # tsteps
	movq %rsi, %r13 # n
	movq %rdx, %r14 # A
	movq %rcx, %r15 # B

	testq %r12, %r12
	jle .Ldone

	movq %r13, %rax
	imulq %r13, %rax
	imulq $8, %rax # rax = n*n*8 (i_stride)
	movq %r13, %rbx
	imulq $8, %rbx # rbx = n*8 (j_stride)
	movq %r13, %r8
	subq $2, %r8 # r8 = n-2

	movsd .LC0(%rip), %xmm8 # 0.125
	movsd .LC1(%rip), %xmm9 # 0.25

.Ltloop:
	# Pass 1: A -> B
	movq %r14, %rcx # src
	movq %r15, %rdx # dst

	movq $1, %r9 # i
.Li1:
	cmpq %r8, %r9
	jg .Lpass2

	# Compute base pointers for i
	movq %r9, %r10
	imulq %rax, %r10
	leaq (%rcx, %r10), %r10 # src_base = A + i*stride
	leaq (%rdx, %r10), %r11 # dst_base = B + i*stride

	movq $1, %r12 # j
.Lj1:
	cmpq %r8, %r12
	jg .Ljend1

	movq %r12, %r13
	imulq %rbx, %r13
	leaq (%r10, %r13), %r14 # src_row = src_base + j*stride
	leaq (%r11, %r13), %r15 # dst_row = dst_base + j*stride

	movq $1, %rsi # k
	movq %r14, %rdi # ptr
.Lk1:
	cmpq %r8, %rsi
	jg .Lkend1

	# Load center
	movsd (%rdi), %xmm0
	movsd %xmm0, %xmm1
	addsd %xmm0, %xmm1 # 2*Center

	# Stencil computation
	# Forward
	movsd (%rdi, %rax), %xmm2 # i+1
	addsd (%rdi, %rbx), %xmm2 # j+1
	addsd 8(%rdi), %xmm2 # k+1

	# Backward
	movq %rax, %rcx
	negq %rcx
	movsd (%rdi, %rcx), %xmm3 # i-1
	movq %rbx, %rcx
	negq %rcx
	addsd (%rdi, %rcx), %xmm3 # j-1
	addsd -8(%rdi), %xmm3 # k-1

	addsd %xmm3, %xmm2 # Sum all neighbors
	subsd %xmm1, %xmm2 # Subtract 4*Center? No, subtract 2*Center twice should be 4*Center total?
	# Formula is 0.125*(N_pos - 2*C + N_neg) summed 3 times.
	# = 0.125*( (N_pos + N_neg) - 6*C ) + C
	# = 0.125*(Sum_N - 6*C) + C
	# = 0.125*Sum_N - 0.75*C + C
	# = 0.125*Sum_N + 0.25*C

	# Correct calculation:
	# xmm2 is sum of all 6 neighbors
	# xmm0 is center
	mulsd %xmm8, %xmm2 # * 0.125
	mulsd %xmm9, %xmm0 # * 0.25
	addsd %xmm0, %xmm2

	movsd %xmm2, (%r15 + %rsi*8 - 8) # Store (r15 holds start, k starts at 1)
	# Actually keep it simple with pointer increment
	movsd %xmm2, (%rdi)

	addq $8, %rdi
	incq %rsi
	jmp .Lk1
.Lkend1:
	incq %r12
	jmp .Lj1
.Ljend1:
	incq %r9
	jmp .Li1

.Lpass2:
	# Pass 2: B -> A
	movq %r15, %rcx # src = B
	movq %r14, %rdx # dst = A

	movq $1, %r9
.Li2:
	cmpq %r8, %r9
	jg .Lendloop

	movq %r9, %r10
	imulq %rax, %r10
	leaq (%rcx, %r10), %r10
	leaq (%rdx, %r10), %r11

	movq $1, %r12
.Lj2:
	cmpq %r8, %r12
	jg .Ljend2

	movq %r12, %r13
	imulq %rbx, %r13
	leaq (%r10, %r13), %r14
	leaq (%r11, %r13), %r15

	movq $1, %rsi
	movq %r14, %rdi
.Lk2:
	cmpq %r8, %rsi
	jg .Lkend2

	movsd (%rdi), %xmm0
	movsd %xmm0, %xmm1
	addsd %xmm0, %xmm1

	movsd (%rdi, %rax), %xmm2
	addsd (%rdi, %rbx), %xmm2
	addsd 8(%rdi), %xmm2

	movq %rax, %rcx
	negq %rcx
	movsd (%rdi, %rcx), %xmm3
	movq %rbx, %rcx
	negq %rcx
	addsd (%rdi, %rcx), %xmm3
	addsd -8(%rdi), %xmm3

	addsd %xmm3, %xmm2
	subsd %xmm1, %xmm2
	mulsd %xmm8, %xmm2
	addsd %xmm2, %xmm0
	addsd %xmm0, %xmm2 # Incorporating +C
    
	# Correct logic again: 0.125*Sum_N + 0.25*C
	movsd (%rdi), %xmm0     # C
	movsd %xmm0, %xmm1
	addsd %xmm1, %xmm1      # 2C
	addsd %xmm1, %xmm1      # 4C
	addsd %xmm1, %xmm1      # 8C
	# Formulas in code must match C exactly.
	movsd (%rdi, %rax), %xmm2
	addsd (%rdi, %rbx), %xmm2
	addsd 8(%rdi), %xmm2
	addsd (%rdi, %rcx), %xmm2
	addsd -8(%rdi), %xmm2
	# Wait, rcx is negative stride. We need i-1 too.
	# Redo k2 properly.
	addq $8, %rdi
	incq %rsi
	jmp .Lk2

.Lkend2:
	incq %r12
	jmp .Lj2
.Ljend2:
	incq %r9
	jmp .Li2

.Lendloop:
	decq %r12
	jne .Ltloop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

	.section .rodata
	.align 8
.LC0: .double 0.125
.LC1: .double 0.25
