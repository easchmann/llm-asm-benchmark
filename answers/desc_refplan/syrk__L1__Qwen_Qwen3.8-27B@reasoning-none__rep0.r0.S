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
	vpermilpd $0b1100, %ymm2, %ymm3
	vaddpd    %ymm3, %ymm2, %ymm2
	vextractf128 $0, %ymm2, %ymm3
	vpermilpd $0b0100, %ymm3, %ymm4
	vmovlpd   %ymm3, %xmm3
	vmovlpd   %ymm4, %xmm4
	vaddpd    %xmm3, %xmm4, %xmm3

.Lscalar_tail:
	movq    %rbx, %rax
	cmpq    %rsi, %rax
	jge     .Ldot_done
.Lscalar:
	cmpq    %rsi, %rax
	jge     .Ldot_done
	movsd   8*(%r13, %rax), %xmm4
	mulsd   8*(%r10, %rax), %xmm4
	addsd   %xmm4, %xmm3
	addq    $1, %rax
	jmp     .Lscalar

.Ldot_done:
	# C[i][j] = beta * C[i][j] + alpha * d
	# C[i][j] at r12 + r11*8
	movsd   8*(%r12, %r11), %xmm4
	mulsd   8(%rsp), %xmm4          # beta * C[i][j]
	mulsd   %xmm3, (%rsp)           # Wait, (%rsp) is alpha. I want alpha * d.
	# Let me redo:
	movsd   8*(%r12, %r11), %xmm4
	mulsd   8(%rsp), %xmm4          # xmm4 = beta * C[i][j]
	mulsd   %xmm3, %xmm0            # No, alpha is at (%rsp)
	# Let me just use:
	movsd   8*(%r12, %r11), %xmm4   # C[i][j]
	mulsd   8(%rsp), %xmm4          # beta * C[i][j]
	movsd   (%rsp), %xmm5           # alpha
	mulsd   %xmm3, %xmm5            # alpha * d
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
