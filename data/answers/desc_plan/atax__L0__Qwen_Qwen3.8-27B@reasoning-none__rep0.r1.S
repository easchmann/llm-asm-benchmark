	.text
	.globl atax
	.type atax, @function
	.p2align 4

atax:
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx
	pushq %rbp

	# Save arguments to callee-saved registers
	movq %rdi, %r12      # r12 = m
	movq %rsi, %rbx      # rbx = n
	movq %rdx, %r13      # r13 = A
	movq %rcx, %r14      # r14 = x
	movq %r8,  %r15      # r15 = y
	movq %r9,  %rbp      # rbp = tmp

	# Ensure 16-byte stack alignment
	# We pushed 6 registers (48 bytes). 
	# Before call, rsp % 16 == 8 (due to return address).
	# After 6 pushes: rsp % 16 == 8 - 48 mod 16 = 8 - 0 = 8.
	# So we need to adjust rsp by 8 bytes to align.
	subq $8, %rsp

	vxorps %ymm0, %ymm0

	# Zero out y[0..n-1]
	movq %rbx, %rax      # rax = n
	shrq $2, %rax        # rax = n/4
	movq %rax, %rcx      # rcx = vector loop counter
	testq %rcx, %rcx
	jz .L_y_zero_tail

.L_y_zero_loop:
	vmovaps %ymm0, (0*4+0)(%r15,%rcx,8)  # offset 0, scale 8
	incq %rcx
	cmpq %rax, %rcx
	jne .L_y_zero_loop

.L_y_zero_tail:
	movq %rbx, %rax
	andq $3, %rax        # rax = n % 4
	testq %rax, %rax
	jz .L_main_loop

.L_y_zero_scalar:
	vmovsd %xmm0, 0*4(%r15,%rax,8)
	decq %rax
	jnz .L_y_zero_scalar

.L_main_loop:
	movq $0, %r10        # r10 = i (outer loop counter)
	cmpq %r12, %r10
	je .L_epilogue

.L_outer_loop:
	# r8 = A_row_base = A + i * n * 8
	movq %r10, %r8
	imulq %rbx, %r8
	leaq 0*4(%r13,%r8,8), %r8

	# Compute dot product: tmp[i] = sum(A_row[j] * x[j])
	vxorps %ymm1, %ymm1    # ymm1 = accumulator

	movq %rbx, %rax
	shrq $2, %rax          # rax = n/4
	movq %rax, %rcx        # rcx = vector loop counter
	testq %rcx, %rcx
	jz .L_dot_tail

.L_dot_loop:
	vmovupd 0*4(%r8,%rcx,8), %ymm2   # ymm2 = A_row[j..j+3]
	vmovupd 0*4(%r14,%rcx,8), %ymm3  # ymm3 = x[j..j+3]
	vfmadd231pd %ymm3, %ymm2, %ymm1  # ymm1 += ymm3 * ymm2
	incq %rcx
	cmpq %rax, %rcx
	jne .L_dot_loop

.L_dot_tail:
	movq %rbx, %rax
	andq $3, %rax          # rax = n % 4
	testq %rax, %rax
	jz .L_dot_reduce

	movq %rbx, %r11        # r11 = tail start index
	subq %rax, %r11
.L_dot_scalar:
	vmovsd 0*4(%r8,%r11,8), %xmm4
	vmovsd 0*4(%r14,%r11,8), %xmm5
	vmulsd %xmm5, %xmm4, %xmm5
	vaddsd %xmm5, %xmm1, %xmm1  # Only adds to lower 64 bits of ymm1
	incq %r11
	cmpq %rbx, %r11
	jne .L_dot_scalar

.L_dot_reduce:
	# Reduce ymm1 to scalar
	# ymm1 = [s0, s1, s2, s3]
	vextractf128 $1, %ymm1, %xmm2
	vaddpd %xmm2, %xmm1, %xmm1
	# xmm1 = [s0+s2, s1+s3, ?, ?]
	# Add lane 0 and lane 1
	vpermilpd $0x1, %xmm1, %xmm2, %xmm2  # xmm2 = [lane1, lane0, ...]
	vaddpd %xmm1, %xmm2, %xmm1           # xmm1 = [lane0+lane1, ...]
	# Store to tmp[i]
	vmovsd %xmm1, 0*4(%rbp,%r10,8)

	# Update y[j] += A_row[j] * tmp[i]
	vbroadcastsd %xmm1, %ymm1   # ymm1 = [tmp_i, tmp_i, tmp_i, tmp_i]

	movq %rbx, %rax
	shrq $2, %rax
	movq %rax, %rcx
	testq %rcx, %rcx
	jz .L_y_update_tail

.L_y_update_loop:
	vmovupd 0*4(%r8,%rcx,8), %ymm2
	vmovupd 0*4(%r15,%rcx,8), %ymm3
	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm2, %ymm3, %ymm3
	vmovupd 0*4(%r15,%rcx,8), %ymm3
	incq %rcx
	cmpq %rax, %rcx
	jne .L_y_update_loop

.L_y_update_tail:
	movq %rbx, %rax
	andq $3, %rax
	testq %rax, %rax
	jz .L_next_row

.L_y_update_scalar:
	vmovsd 0*4(%r8,%rax,8), %xmm4
	vmulsd %xmm1, %xmm4, %xmm4
	vmovsd 0*4(%r15,%rax,8), %xmm5
	vaddsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, 0*4(%r15,%rax,8)
	decq %rax
	jnz .L_y_update_scalar

.L_next_row:
	incq %r10
	cmpq %r12, %r10
	jne .L_outer_loop

.L_epilogue:
	addq $8, %rsp
	popq %rbp
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	ret

	.size atax, .-atax
