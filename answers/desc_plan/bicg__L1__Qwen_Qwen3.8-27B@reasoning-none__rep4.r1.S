	.text
	.globl bicg
	.type bicg, @function
	.section .rodata
.zero:
	.long 0, 0, 0, 0

bicg:
	# Arguments:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# [rsp+8] = r

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Setup
	movq    8(%rsp), %r11      # r pointer
	movq    %rdi, %rbx         # m
	movq    %rdx, %r12         # A base
	movq    %rcx, %r13         # s base
	movq    %r9,  %r14         # p base
	movq    %r8,  %r15         # q base

	# Zero out s (m doubles)
	movq    %r13, %rax         # write pointer
	movl    %ebx, %ecx         # counter
.Lzero_loop:
	testl   %ecx, %ecx
	je      .Lzero_done
	cmpl    $4, %ecx
	jl      .Lzero_tail
	movaps  .zero(%rip), %ymm0
	vmovapd %ymm0, 0(%rax)
	addq    $32, %rax
	subl    $4, %ecx
	jmp     .Lzero_loop
.Lzero_tail:
	testl   %ecx, %ecx
	je      .Lzero_done
	# ecx is 1, 2, or 3
	cmpl    $2, %ecx
	jl      .Lzero_one
	vmovsd  .zero(%rip), %xmm0
	movsd   %xmm0, 0(%rax)
	movsd   8(%rax), %xmm1
	vmovsd  .zero(%rip), %xmm1
	# Actually just zero two
	# Simpler:
.Lzero_two:
	movsd   %xmm0, 0(%rax)
	movsd   %xmm0, 8(%rax)
	addq    $16, %rax
	subl    $2, %ecx
	jmp     .Lzero_done
.Lzero_one:
	movsd   %xmm0, 0(%rax)
.Lzero_done:

	# Outer loop over n rows
	movq    %rsi, %r12         # i counter (n)
	# We need to preserve n, but we're using r12 for A base. Let's use a different reg.
	# Actually, we saved r12. Let's use r12 for i counter? No, we need A base.
	# Let's use %r13 for s base, but we need i counter.
	# Let's use %rdi for i counter? No, rdi is m.
	# Let's use %rsi for i counter? It's n.
	# We can just use %rsi directly as the counter and decrement it.
	# But we need to know when we're done.
	# Let's use %r13 for s base, but we already have it.
	# Let's use a new register. We have %r14 (p base), %r15 (q base).
	# Let's use %r13 for i counter? No, r13 is s base.
	# Let's just use %rsi as the remaining count and decrement.
	# But we also need to advance A pointer.
	# Let's store m*8 in a register to advance A.
	movq    %rbx, %r14
	imulq   $8, %r14           # r14 = m * 8 (byte offset per row)

.Louter_loop:
	# Initialize q[i] accumulator
	vxorpd  %xmm6, %xmm6       # accumulator for q[i]

	# Load r[i] and broadcast
	movsd   0(%r11), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# Setup inner loop pointers
	movq    %r12, %rax         # A row pointer
	movq    %r13, %rsi         # s pointer
	movq    %r9,  %rdi         # p pointer
	movl    %ebx, %ecx         # j counter (m)

.Linner_loop:
	testl   %ecx, %ecx
	je      .Linner_done
	cmpl    $4, %ecx
	jl      .Linner_tail
	# Load 4 doubles from A
	vmovapd 0(%rax), %ymm2
	# Load 4 doubles from p
	vmovapd 0(%rdi), %ymm3
	# Multiply for dot product
	vmulpd  %ymm2, %ymm3, %ymm3
	# Reduce ymm3 to scalar
	vextractf128 $1, %ymm3, %xmm4
	vaddpd  %xmm3, %xmm4, %xmm4
	vhaddpd %xmm4, %xmm4, %xmm4
	vaddpd  %xmm4, %xmm6, %xmm6
	# Update s
	vmulpd  %ymm1, %ymm2, %ymm2    # r[i] * A[4]
	vaddpd  0(%rsi), %ymm2, %ymm2  # s[4] + r[i]*A[4]
	vmovapd %ymm2, 0(%rsi)
	# Advance
	addq    $32, %rax
	addq    $32, %rdi
	addq    $32, %rsi
	subl    $4, %ecx
	jmp     .Linner_loop

.Linner_tail:
	# Handle 1, 2, or 3 remaining
	cmpl    $1, %ecx
	jl      .Linner_one
	cmpl    $2, %ecx
	jl      .Linner_two
	# 3 remaining
	movsd   0(%rax), %xmm2
	movsd   0(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	movsd   8(%rax), %xmm2
	movsd   8(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	movsd   16(%rax), %xmm2
	movsd   16(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	# s updates for 3
	movsd   0(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  0(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 0(%rsi)
	movsd   8(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  8(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 8(%rsi)
	movsd   16(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  16(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 16(%rsi)
	jmp     .Linner_done
.Linner_two:
	movsd   0(%rax), %xmm2
	movsd   0(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	movsd   8(%rax), %xmm2
	movsd   8(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	movsd   0(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  0(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 0(%rsi)
	movsd   8(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  8(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 8(%rsi)
	jmp     .Linner_done
.Linner_one:
	movsd   0(%rax), %xmm2
	movsd   0(%rdi), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm3, %xmm6, %xmm6
	movsd   0(%rax), %xmm2
	vmulpd  %xmm1, %xmm2, %xmm2
	vaddsd  0(%rsi), %xmm2, %xmm2
	movsd   %xmm2, 0(%rsi)
.Linner_done:
	# Store q[i]
	movsd   %xmm6, 0(%r15)
	# Advance outer loop
	addq    $8, %r15         # q pointer
	addq    $8, %r11         # r pointer
	addq    %r14, %r12       # A pointer (m*8)
	decq    %rsi
	jnz     .Louter_loop

	# Done
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size bicg, .-bicg
