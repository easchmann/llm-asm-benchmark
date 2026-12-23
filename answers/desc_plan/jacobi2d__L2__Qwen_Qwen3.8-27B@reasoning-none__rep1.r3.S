	.section .text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq %rdi, %r11        # save tsteps
	cmpq $3, %rsi
	jl  .Ldone
	cmpq $0, %r11
	jle .Ldone

	# row_stride_bytes = n * 8
	movq %rsi, %rbx
	shlq $3, %rbx

	# Load constant 0.2 into xmm0, broadcast to ymm0
	movsd .Lzero_dot_two, %xmm0
	vbroadcastsd %xmm0, %ymm0

.Ltime_loop:
	testq %r11, %r11
	jle .Ldone

	# ---- Pass 1: A -> B ----
	movq $1, %r12          # i = 1
	leaq (%rdx,%rbx), %r14   # r14 = A + 1*stride
	leaq (%rcx,%rbx), %r15   # r15 = B + 1*stride

.Lp1_row:
	# Check if i < n-1 (i.e., i <= n-2)
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r12
	jge .Lp1_row_done

	# Vector loop: j from 1, step 4, while j < 1 + 4*((n-2)/4)
	movq %rsi, %rax
	subq $2, %rax
	shrq $2, %rax          # vec_count = (n-2)/4
	movq $1, %r13          # j = 1
	leaq (%rax,4), %r14    # r14 = 4*vec_count
	addq $1, %r14          # r14 = 1 + 4*vec_count (j upper bound exclusive)

.Lp1_vec_check:
	cmpq %r14, %r13
	jge .Lp1_scalar_start

	# Load 5 vectors from A
	movq %r13, %rax
	shlq $3, %rax          # rax = j * 8
	leaq (%r15,%rax), %r14 # r14 = &A[i][j]  (source pointer for this row)

	vmovupd (%r14), %ymm1        # center
	vmovupd -8(%r14), %ymm2      # left
	vmovupd 8(%r14), %ymm3       # right
	vmovupd -%rbx(%r14), %ymm4   # up
	vmovupd %rbx(%r14), %ymm5    # down

	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm4, %ymm1, %ymm1
	vaddpd %ymm5, %ymm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm1

	# Store to B
	movq %r13, %rax
	shlq $3, %rax
	leaq (%r15,%rax), %r14      # r14 = &B[i][j]
	vmovupd %ymm1, (%r14)

	addq $4, %r13
	jmp .Lp1_vec_check

.Lp1_scalar_start:
.Lp1_scalar_check:
	# j < n-1
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r13
	jge .Lp1_row_next

	# Scalar: load from A, store to B
	movq %r13, %rax
	shlq $3, %rax
	leaq (%r14,%rax), %r14      # r14 = &A[i][j]
	movsd (%r14), %xmm1
	movsd -8(%r14), %xmm2
	movsd 8(%r14), %xmm3
	movsd -%rbx(%r14), %xmm4
	movsd %rbx(%r14), %xmm5

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1
	mulsd %xmm0, %xmm1

	movq %r13, %rax
	shlq $3, %rax
	leaq (%r15,%rax), %r14      # r14 = &B[i][j]
	movsd %xmm1, (%r14)

	incl %r13
	jmp .Lp1_scalar_check

.Lp1_row_next:
	incl %r12
	addq %rbx, %r14
	addq %rbx, %r15
	jmp .Lp1_row

.Lp1_row_done:
	# ---- Pass 2: B -> A ----
	movq $1, %r12
	leaq (%rcx,%rbx), %r14   # r14 = B + 1*stride (source)
	leaq (%rdx,%rbx), %r15   # r15 = A + 1*stride (dest)

.Lp2_row:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r12
	jge .Lp2_row_done

	# Vector loop
	movq %rsi, %rax
	subq $2, %rax
	shrq $2, %rax
	movq $1, %r13
	leaq (%rax,4), %r14
	addq $1, %r14

.Lp2_vec_check:
	cmpq %r14, %r13
	jge .Lp2_scalar_start

	movq %r13, %rax
	shlq $3, %rax
	leaq (%r14,%rax), %r14    # r14 = &B[i][j] (source)

	vmovupd (%r14), %ymm1
	vmovupd -8(%r14), %ymm2
	vmovupd 8(%r14), %ymm3
	vmovupd -%rbx(%r14), %ymm4
	vmovupd %rbx(%r14), %ymm5

	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm4, %ymm1, %ymm1
	vaddpd %ymm5, %ymm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm1

	movq %r13, %rax
	shlq $3, %rax
	leaq (%r15,%rax), %r14    # r14 = &A[i][j] (dest)
	vmovupd %ymm1, (%r14)

	addq $4, %r13
	jmp .Lp2_vec_check

.Lp2_scalar_start:
.Lp2_scalar_check:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r13
	jge .Lp2_row_next

	movq %r13, %rax
	shlq $3, %rax
	leaq (%r14,%rax), %r14    # r14 = &B[i][j] (source)
	movsd (%r14), %xmm1
	movsd -8(%r14), %xmm2
	movsd 8(%r14), %xmm3
	movsd -%rbx(%r14), %xmm4
	movsd %rbx(%r14), %xmm5

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1
	mulsd %xmm0, %xmm1

	movq %r13, %rax
	shlq $3, %rax
	leaq (%r15,%rax), %r14    # r14 = &A[i][j] (dest)
	movsd %xmm1, (%r14)

	incl %r13
	jmp .Lp2_scalar_check

.Lp2_row_next:
	incl %r12
	addq %rbx, %r14
	addq %rbx, %r15
	jmp .Lp2_row

.Lp2_row_done:
	decq %r11
	jmp .Ltime_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.Lzero_dot_two:
	.quad 0x3FBB333333333333

	.section .text
