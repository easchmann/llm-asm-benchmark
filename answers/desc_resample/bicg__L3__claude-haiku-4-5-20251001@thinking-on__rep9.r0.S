.globl bicg
.align 16
bicg:
	push %rbp
	movq %rsp, %rbp
	
	movq 16(%rbp), %r10  # r10 = r pointer
	
	xorq %rax, %rax      # i = 0 for column loop
	
loop_s_col:
	cmpq %rdi, %rax      # i < m?
	jge loop_q_start
	
	movsd $0.0, %xmm0    # accumulator for s[i]
	xorq %r11, %r11      # j = 0 for row loop
	
loop_s_row:
	cmpq %rsi, %r11      # j < n?
	jge store_s
	
	movq %r11, %r12
	imulq %rdi, %r12     # r12 = j * m
	addq %rax, %r12      # r12 = j * m + i
	movsd (%rdx, %r12, 8), %xmm1  # load A[j*m + i]
	movsd (%r10, %r11, 8), %xmm2  # load r[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	incq %r11
	jmp loop_s_row
	
store_s:
	movsd %xmm0, (%rcx, %rax, 8)
	incq %rax
	jmp loop_s_col
	
loop_q_start:
	xorq %rax, %rax      # i = 0 for row loop
	
loop_q_row:
	cmpq %rsi, %rax      # i < n?
	jge finish
	
	movsd $0.0, %xmm0    # accumulator for q[i]
	xorq %r11, %r11      # j = 0 for column loop
	
loop_q_col:
	cmpq %rdi, %r11      # j < m?
	jge store_q
	
	movq %rax, %r12
	imulq %rdi, %r12     # r12 = i * m
	addq %r11, %r12      # r12 = i * m + j
	movsd (%rdx, %r12, 8), %xmm1  # load A[i*m + j]
	movsd (%r9, %r11, 8), %xmm2   # load p[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	incq %r11
	jmp loop_q_col
	
store_q:
	movsd %xmm0, (%r8, %rax, 8)
	incq %rax
	jmp loop_q_row
	
finish:
	leave
	ret
