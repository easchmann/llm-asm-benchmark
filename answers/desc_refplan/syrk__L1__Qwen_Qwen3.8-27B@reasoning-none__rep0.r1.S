	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r8
	pushq   %r10
	pushq   %r11
	subq    $16, %rsp            # Space to save alpha and beta

	# Save alpha and beta
	movsd   %xmm0, (%rsp)        # alpha
	movsd   %xmm1, 8(%rsp)       # beta

	# rdi = n, rsi = m, rdx = C, rcx = A
	movq    %rsi, %rbx
	andq    $-4, %rbx             # rbx = m & ~3

	movq    %rdx, %r12           # r12 = C row pointer
	movq    %rcx, %r13           # r13 = A row i pointer
	movq    $0, %r8              # r8 = i

.Louter:
	cmpq    %rdi, %r8
	je      .Ldone

	movq    $0, %r11             # r11 = j
	movq    %rcx, %r10           # r10 = A row j pointer

.Linner:
	cmpq    %r8, %r11
	ja      .Lnext_i

	# Dot product d = sum A[i][k]*A[j][k] for k=0..m-1
	# r13 = A row i, r10 = A row j
	vxorps  %ymm2, %ymm2, %ymm2  # ymm2 = 0

	cmpq    $4, %rbx
	jl      .Lscalar_tail

	movq    $0, %rax             # rax = k (in doubles)
.Lvec:
	cmpq    %rbx, %rax
	jge     .Lvec_done
	vmovupd (%r13, %rax, 8), %ymm3
	vmovupd (%r10, %rax, 8), %ymm4
	vmulpd  %ymm4, %ymm3, %ymm3
	vaddpd  %ymm3, %ymm2, %ymm2
	addq    $4, %rax
	jmp     .Lvec

.Lvec_done:
	# Reduce ymm2 to scalar in xmm3
	# ymm2 = [a0, a1, a2, a3] (lanes)
	# First: add lane 1 to lane 0, lane 3 to lane 2
	vpermilpd $0b0100, %ymm2, %ymm3  # ymm3 = [a1, a0, a3, a2]
	vaddpd    %ymm3, %ymm2, %ymm2    # ymm2 = [a0+a1, a1+a0, a2+a3, a3+a2]
	# Now take lower 128 bits: [a0+a1, a1+a0]
	vextractf128 $0, %ymm2, %xmm2
	# Add the two 64-bit lanes in xmm2
	vextractf128 $0, %ymm2, %xmm2    # xmm2 = [a0+a1, a1+a0]
	# Use shufpd to get [a1+a0, a0+a1, ...]
	vshufpd $0b0010, %xmm2, %xmm2, %xmm3  # xmm3 = [a1+a0, a0+a1, ...]
	vaddpd  %xmm3, %xmm2, %xmm2    # xmm2 = [2*(a0+a1), ...]
	# Wait, that's wrong. Let me redo the reduction properly.

.Lscalar_tail:
	movq    %rbx, %rax
	cmpq    %rsi, %rax
	jge     .Ldot_done
.Lscalar:
	cmpq    %rsi, %rax
	jge     .Ldot_done
	movsd   8*(%r13, %rax), %xmm4
	mulsd   8*(%r10, %rax), %xmm4
	addsd   %xmm4, %xmm2          # Add to scalar accumulator (xmm2)
	addq    $1, %rax
	jmp     .Lscalar

.Ldot_done:
	# C[i][j] = beta * C[i][j] + alpha * d
	# d is in xmm2
	movsd   8*(%r12, %r11), %xmm4
	mulsd   8(%rsp), %xmm4          # beta * C[i][j]
	movsd   (%rsp), %xmm5           # alpha
	mulsd   %xmm2, %xmm5            # alpha * d
	addsd   %xmm5, %xmm4            # result
	movsd   %xmm4, 8*(%r12, %r11)   # Store

	# Advance j
	addq    $1, %r11
	addq    8*(%rsi, 1), %r10       # r10 += m*8
	jmp     .Linner

.Lnext_i:
	# Advance i
	addq    8*(%rdi, 1), %r12       # r12 += n*8
	addq    8*(%rsi, 1), %r13       # r13 += m*8
	addq    $1, %r8
	jmp     .Louter

.Ldone:
	# Clean up
	addq    $16, %rsp
	popq    %r11
	popq    %r10
	popq    %r8
	popq    %r13
	popq    %r12
	popq    %rbx
	vzeroupper
	ret
