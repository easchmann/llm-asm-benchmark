	.globl trmm
	.type trmm, @function
	.align 16

trmm:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12       # m
	movq    %rsi, %r13       # n
	movq    %rdx, %r14       # A
	movq    %rcx, %r15       # B
	# %xmm0 = alpha

	# Pre-broadcast alpha into ymm2
	vbroadcastsd %xmm0, %ymm2

	# Compute strides
	movq    %r13, %rbx
	shlq    $3, %rbx         # rbx = B_stride = n * 8
	movq    %r12, %r9
	shlq    $3, %r9          # r9 = A_stride = m * 8

	# Outer loop: i = 0, 1, ..., m-1
	xorq    %r10, %r10       # i = 0

.Louter:
	# B_row_i = B + i * B_stride
	movq    %r10, %rax
	imulq   %rbx, %rax
	leaq    (%r15, %rax), %rsi

	# Check if k loop needed: (i+1) < m
	leaq    1(%r10), %r11
	cmpq    %r12, %r11
	jge     .Lscale

	# A pointer: &A[(i+1)*m + i] = A + i*8 + (i+1)*A_stride
	leaq    (%r14, %r10, 8), %rdi
	movq    %r10, %rax
	leaq    1(%rax), %rax
	imulq   %r9, %rax
	addq    %rax, %rdi

	# B pointer: &B[(i+1)*n + 0] = B + (i+1)*B_stride
	movq    %r10, %rax
	leaq    1(%rax), %rax
	imulq   %rbx, %rax
	leaq    (%r15, %rax), %rcx

	# K loop: k = i+1 to m-1
.Lkloop:
	# Broadcast scalar a = A[k*m + i]
	vbroadcastsd (%rdi), %ymm0

	# Vectorized J loop: 4 doubles per iteration
	movq    %r13, %r8
	shrq    $2, %r8              # r8 = n / 4
	xorq    %rdx, %rdx          # rdx = byte offset within row

	testq   %r8, %r8
	jz      .Ljtail

.Ljloop:
	vmovupd  (%rcx, %rdx), %ymm3
	vmulpd   %ymm0, %ymm3, %ymm3
	vaddpd   (%rsi, %rdx), %ymm3, %ymm3
	vmovupd  %ymm3, (%rsi, %rdx)
	addq     $32, %rdx
	decq     %r8
	jnz      .Ljloop

	# Scalar tail for J loop (n % 4 remaining elements)
.Ljtail:
	movq    %r13, %rax
	andq    $3, %rax
	testq   %rax, %rax
	jz      .Ljtail_done

	movsd   (%rdi), %xmm1

.Ljtail_loop:
	movsd   (%rcx, %rdx), %xmm3
	mulsd   %xmm1, %xmm3
	addsd   (%rsi, %rdx), %xmm3
	movsd   %xmm3, (%rsi, %rdx)
	addq    $8, %rdx
	decq    %rax
	jnz     .Ljtail_loop
.Ljtail_done:

	# Advance pointers for next k
	addq    %r9, %rdi
	addq    %rbx, %rcx
	incq    %r11
	cmpq    %r12, %r11
	jl      .Lkloop

	# Scale B_row_i by alpha
.Lscale:
	movq    %r13, %r8
	shrq    $2, %r8              # r8 = n / 4
	xorq    %rdx, %rdx

	testq   %r8, %r8
	jz      .Lscale_tail

.Lscale_loop:
	vmovupd  (%rsi, %rdx), %ymm3
	vmulpd   %ymm2, %ymm3, %ymm3
	vmovupd  %ymm3, (%rsi, %rdx)
	addq     $32, %rdx
	decq     %r8
	jnz      .Lscale_loop

	# Scalar tail for scaling
.Lscale_tail:
	movq    %r13, %rax
	andq    $3, %rax
	testq   %rax, %rax
	jz      .Lscale_done

.Lscale_tail_loop:
	movsd   (%rsi, %rdx), %xmm3
	mulsd   %xmm0, %xmm3
	movsd   %xmm3, (%rsi, %rdx)
	addq    $8, %rdx
	decq    %rax
	jnz     .Lscale_tail_loop
.Lscale_done:

	# Next i
	incq    %r10
	cmpq    %r12, %r10
	jl      .Louter

	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size trmm, .-trmm
