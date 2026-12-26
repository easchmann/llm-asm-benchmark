# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r16
	
	# Save inputs
	mov %rdi, %rbx        # rbx = n
	mov %rsi, %r12        # r12 = A
	mov %rdx, %r13        # r13 = B
	mov %r8,  %r14        # r14 = x
	mov %r9,  %r15        # r15 = y
	# rcx = tmp (unused)
	
	# Save alpha and beta
	movsd %xmm0, -8(%rbp)   # alpha
	movsd %xmm1, -16(%rbp)  # beta
	
	# Loop over rows i = 0 to n-1
	mov $0, %r16         # r16 = i
	
.row_loop:
	cmp %rbx, %r16
	je .row_loop_done
	
	# Initialize accumulators
	pxor %xmm2, %xmm2    # sum_A = 0.0
	pxor %xmm3, %xmm3    # sum_B = 0.0
	
	# Inner loop over columns j = 0 to n-1
	mov $0, %r11         # r11 = j (using r11 as temporary, it's caller-saved)
	
.col_loop:
	cmp %rbx, %r11
	je .col_loop_done
	
	# Compute index = i * n + j
	mov %r16, %rax
	imul %rbx, %rax      # rax = i * n
	add %r11, %rax       # rax = i * n + j
	
	# Load A[i*n + j]
	sal $3, %rax         # rax = (i*n + j) * 8
	add %r12, %rax       # rax = &A[i*n + j]
	movsd 0(%rax), %xmm4  # xmm4 = A[i*n + j]
	
	# Load B[i*n + j]
	mov %r16, %rax
	imul %rbx, %rax
	add %r11, %rax
	sal $3, %rax
	add %r13, %rax
	movsd 0(%rax), %xmm5  # xmm5 = B[i*n + j]
	
	# Load x[j]
	mov %r11, %rax
	sal $3, %rax
	add %r14, %rax
	movsd 0(%rax), %xmm6  # xmm6 = x[j]
	
	# sum_A += A[i*n + j] * x[j]
	mulsd %xmm6, %xmm4
	addsd %xmm4, %xmm2
	
	# sum_B += B[i*n + j] * x[j]
	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm3
	
	inc %r11
	jmp .col_loop
	
.col_loop_done:
	# y[i] = alpha * sum_A + beta * sum_B
	movsd -8(%rbp), %xmm0   # alpha
	movsd -16(%rbp), %xmm1  # beta
	
	mulsd %xmm0, %xmm2      # xmm2 = alpha * sum_A
	mulsd %xmm1, %xmm3      # xmm3 = beta * sum_B
	addsd %xmm3, %xmm2      # xmm2 = alpha*sum_A + beta*sum_B
	
	# Store to y[i]
	mov %r16, %rax
	sal $3, %rax             # rax = i * 8
	add %r15, %rax           # rax = &y[i]
	movsd %xmm2, 0(%rax)
	
	inc %r16
	jmp .row_loop
	
.row_loop_done:
	pop %r16
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	
	.size gesummv, .-gesummv
