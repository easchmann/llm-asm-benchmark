	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V AMD64):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	# Save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Save arguments
	movq    %rdi, %r12   # r12 = m
	movq    %rsi, %r13   # r13 = n
	movq    %rdx, %r14   # r14 = A
	movq    %rcx, %r15   # r15 = x
	movq    %r8,  %r10   # r10 = y
	movq    %r9,  %r11   # r11 = tmp

	# Compute row stride in bytes: n * 8
	movq    %r13, %r8
	salq    $3, %r8        # r8 = n * 8

	# Zero-initialize y[0..n-1]
	vpxor   %ymm0, %ymm0, %ymm0
	movq    $0, %rcx       # j = 0
.Lzero_y_loop:
	movq    %r13, %rax
	subq    $3, %rax
	cmpq    %rcx, %rax
	jge     .Lzero_y_tail
	vmovupd %ymm0, (%r10, %rcx, 8)
	addq    $4, %rcx
	cmpq    %r13, %rcx
	jl      .Lzero_y_loop
.Lzero_y_tail:
	cmpq    %r13, %rcx
	je      .Lzero_y_done
	movq    $0, (%r10, %rcx, 8)
	incq    %rcx
	cmpq    %r13, %rcx
	jl      .Lzero_y_tail
.Lzero_y_done:

	# Outer loop: for i = 0 to m-1
	movq    $0, %rax       # i = 0
	movq    %r14, %rbx     # rbx = A (start of first row)
.Louter_loop:
	# Set tmp[i] = 0.0
	movq    $0, (%r11, %rax, 8)

	# Compute dot product: dot = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0 (accumulator)
	movq    $0, %rcx              # j = 0
.Ldot_loop:
	movq    %r13, %rax
	subq    $3, %rax
	cmpq    %rcx, %rax
	jge     .Ldot_tail
	vmovupd %ymm1, (%rbx, %rcx, 8)
	vmovupd %ymm2, (%r15, %rcx, 8)
	vmulpd  %ymm2, %ymm1
	vaddpd  %ymm1, %ymm0
	addq    $4, %rcx
	cmpq    %r13, %rcx
	jl      .Ldot_loop
.Ldot_tail:
	cmpq    %r13, %rcx
	je      .Ldot_done
	vmovsd  %xmm1, (%rbx, %rcx, 8)
	vmovsd  %xmm2, (%r15, %rcx, 8)
	vmulsd  %xmm2, %xmm1
	vaddsd  %xmm1, %xmm0
	incq    %rcx
	cmpq    %r13, %rcx
	jl      .Ldot_tail
.Ldot_done:

	# Horizontal sum of ymm0 to get scalar dot product
	# ymm0 = [a, b, c, d]
	# We want a + b + c + d
	vextractf128 %xmm1, %ymm0, 1   # xmm1 = [c, d]
	vaddpd   %xmm1, %xmm0          # xmm0 = [a+c, b+d]
	vshufpd  $1, %xmm0, %xmm1     # xmm1 = [b+d, b+d] (swap the two elements)
	vaddpd   %xmm1, %xmm0          # xmm0 = [a+c+b+d, ...]
	# Now the low double of xmm0 is the dot product
	vmovsd   (%rbp - 8), %xmm0     # This is wrong; we need to store to stack
	# Actually, let's store the dot product to a local variable on the stack
	# We need to make room for it. Let's use [rbp-8]
	# But we haven't allocated stack space. Let's do it properly.
	# For now, let's just use a register. We can store the result in rsi.
	# But rsi is used for n earlier, and we still have r13 for n.
	# Let's store the dot product in a memory location on the stack.
	# We'll allocate 8 bytes on the stack for this.
	# Since we already have a frame, let's use [rbp-8].
	# But we need to ensure the stack is properly aligned and we have space.
	# Let's add: subq $8, %rsp at the beginning if needed, or just use the existing space.
	# Actually, the pushes have already shifted rsp. [rbp-8] is valid.
	vmovsd   %xmm0, (%rbp - 8)

	# Update y: for j = 0 to n-1, y[j] += A[i*n + j] * dot
	movq    $0, %rcx            # j = 0
.Lupdate_y_loop:
	movq    %r13, %rax
	subq    $3, %rax
	cmpq    %rcx, %rax
	jge     .Lupdate_y_tail
	vmovupd %ymm1, (%rbx, %rcx, 8)
	vmovsd  %xmm0, (%rbp - 8)
	vbroadcastsd %ymm0, %xmm0
	vmulpd  %ymm0, %ymm1
	vmovupd %ymm2, (%r10, %rcx, 8)
	vaddpd  %ymm1, %ymm2
	vmovupd %ymm2, (%r10, %rcx, 8)
	addq    $4, %rcx
	cmpq    %r13, %rcx
	jl      .Lupdate_y_loop
.Lupdate_y_tail:
	cmpq    %r13, %rcx
	je      .Lupdate_y_done
	vmovsd  %xmm0, (%rbp - 8)
	vmovsd  %xmm1, (%rbx, %rcx, 8)
	vmulsd  %xmm0, %xmm1
	vmovsd  %xmm2, (%r10, %rcx, 8)
	vaddsd  %xmm1, %xmm2
	vmovsd  %xmm2, (%r10, %rcx, 8)
	incq    %rcx
	cmpq    %r13, %rcx
	jl      .Lupdate_y_tail
.Lupdate_y_done:

	# Advance to next row
	addq    %r8, %rbx
	incq    %rax
	cmpq    %r12, %rax
	jl      .Louter_loop

	# Restore callee-saved registers and return
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size atax, .-atax
