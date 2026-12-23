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
	movq  %rsi, %rbx   # row_ptr = L (rbx is callee-saved, we saved it)
	movq  %rdx, %r13   # x base
	movq  %rcx, %r14   # y base
	movq  $0, %r8      # i = 0

	.byte 0x66, 0x0f, 0x1f, 0x44, 0x00, 0x00

.outer_loop:
	cmpq  %r12, %r8
	jge   .done

	# m = i + 1
	movq  %r8, %r9     # r9 = m (count remaining)
	incl  %r9
	movl  $0, %r10d    # j = 0

	# Initialize vector accumulator and scalar accumulator
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %xmm0, %xmm0, %xmm0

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

	addl  $4, %r10d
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

	incl  %r10d
	decl  %r9
	jmp   .scalar_loop

.scalar_done:
	# Horizontal sum of ymm2 into xmm1
	# ymm2 has 4 doubles: [d0, d1, d2, d3]
	# xmm1 = [d0, d1, 0, 0]  (movlpd moves low 64 bits)
	movlpd  %ymm2, %xmm1
	# xmm3 = [d2, d3, 0, 0]  (movhpd moves high 64 bits of ymm to xmm)
	movhpd  %ymm2, %xmm3
	# xmm1 = [d0+d2, d1+d3, 0, 0]
	addpd   %xmm3, %xmm1
	# xmm3 = [d1+d3, d0+d2, 0, 0] (shuffle)
	shufpd  $0x1, %xmm1, %xmm3
	# xmm1 = [d0+d1+d2+d3, 0, 0, 0]
	addpd   %xmm3, %xmm1
	# Add scalar remainder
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
