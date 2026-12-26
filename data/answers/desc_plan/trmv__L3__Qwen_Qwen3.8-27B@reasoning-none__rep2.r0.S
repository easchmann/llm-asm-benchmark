	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %rbx

	# rdi = n, rsi = L, rdx = x, rcx = y
	movq  %rdi, %r12   # n
	movq  %rsi, %rbx   # row_ptr = L (rbx is callee-saved, but we saved it)
	movq  %rdx, %r13   # x base
	movq  %rcx, %r14   # y base
	movq  $0, %r8      # i = 0

	.byte 0x66, 0x0f, 0x1f, 0x44, 0x00, 0x00

.outer_loop:
	cmpq  %r12, %r8
	jge   .done

	# m = i + 1
	movq  %r8, %r9     # r9 = m (and we'll use r10 for j)
	incl  %r9
	movq  $0, %r10     # j = 0

	# Initialize vector accumulator
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %xmm0, %xmm0, %xmm0  # scalar remainder accumulator

	# Vector loop: while m >= 4
.vec_loop:
	cmpl  $4, %r9
	jl    .vec_done

	movq  %r10, %r11
	shlq  $3, %r11
	vmovupd (%rbx, %r11), %ymm0
	vmovupd (%r13, %r11), %ymm1
	vfmulpd %ymm0, %ymm1, %ymm1
	vaddpd  %ymm1, %ymm2, %ymm2

	addq  $4, %r10
	subl  $4, %r9
	jmp   .vec_loop

.vec_done:
	# Scalar remainder
.scalar_loop:
	testl %r9, %r9
	jz    .scalar_done

	movq  %r10, %r11
	shlq  $3, %r11
	movsd (%rbx, %r11), %xmm1
	movsd (%r13, %r11), %xmm3
	mulsd %xmm1, %xmm3
	addsd %xmm3, %xmm0

	incl  %r10
	decl  %r9
	jmp   .scalar_loop

.scalar_done:
	# Horizontal sum of ymm2
	movlpd  %ymm2, %xmm1
	movhpd  %ymm2, %xmm3
	addpd   %xmm3, %xmm1
	shufpd  $1, %xmm1, %xmm1, %xmm3
	addpd   %xmm3, %xmm1
	addsd   %xmm1, %xmm0

	# Store to y[i]
	movq  %r8, %r11
	shlq  $3, %r11
	movsd %xmm0, (%r14, %r11)

	# Update row pointer: rbx += n*8
	movq  %r12, %r11
	shlq  $3, %r11
	addq  %r11, %rbx
	incl  %r8
	jmp   .outer_loop

.done:
	vzeroupper
	popq  %rbx
	popq  %r14
	popq  %r13
	popq  %r12
	ret

	.size trmv, .-trmv
