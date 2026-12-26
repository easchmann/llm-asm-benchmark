	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 16(%rsp) = r (7th argument on stack)

	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14

	movq    16(%rsp), %r12          # r12 = r base

	# Zero s[m]
	xorpd   %xmm0, %xmm0
	movq    %rcx, %r13              # r13 = walk ptr over s
	movq    %rdi, %r11
zero_s:
	testq   %r11, %r11
	jz      zero_s_done
	movsd   %xmm0, (%r13)
	addq    $8, %r13
	decq    %r11
	jmp     zero_s
zero_s_done:

	# Zero q[n]
	movq    %r8, %r13
	movq    %rsi, %r11
zero_q:
	testq   %r11, %r11
	jz      zero_q_done
	movsd   %xmm0, (%r13)
	addq    $8, %r13
	decq    %r11
	jmp     zero_q
zero_q_done:

	# Main loop: for each row i in [0, n)
	#   q[i] = sum_j A[i][j]*p[j]
	#   s[j] += A[i][j]*r[i]

	xorq    %r10, %r10              # r10 = i (row index)
row_loop:
	cmpq    %rsi, %r10
	jge     epilogue

	# Load r[i] into xmm3 scalar
	movsd   (%r12, %r10, 8), %xmm3
	vbroadcastsd %xmm3, %ymm3       # broadcast r[i] to ymm

	# Row base address for A[i]: A + i*m*8
	movq    %r10, %r11
	imulq   %rdi, %r11              # r11 = i*m
	leaq    (%rdx, %r11, 8), %r14   # r14 = &A[i][0]

	# q[i] accumulator in xmm4
	pxor    %xmm4, %xmm4

	# Inner loop over j = 0..m-1 in chunks of 4
	xorq    %rbx, %rbx              # rbx = j
	movq    %rcx, %r13              # r13 = &s[0]

inner_loop:
	movq    %rdi, %rax
	subq    %rbx, %rax              # remaining
	cmpq    $4, %rax
	jl      inner_tail

	# Process 4 elements
	vmovupd (%r14, %rbx, 8), %ymm1   # A[i][j..j+3]
	vmovupd (%r9,  %rbx, 8), %ymm2   # p[j..j+3]
	vmovupd (%r13, %rbx, 8), %ymm0   # s[j..j+3]

	vfmadd231pd %ymm3, %ymm1, %ymm0  # s += A*r[i]
	vmovupd %ymm0, (%r13, %rbx, 8)

	vfmadd231pd %ymm3, %ymm1, %ymm2  # oops, overwrite; use different tactic below
	# Actually we want q_acc += sum(A[i][j+k]*p[j+k]) for k=0..3.
	# Recompute properly: xmm2 = A*p elementwise for the tail/quad, then hsum.
	vmovupd (%r14, %rbx, 8), %ymm1   # reload A[i][j..j+3]
	vmovupd (%r9,  %rbx, 8), %ymm2   # reload p[j..j+3]
	vmulpd  %ymm1, %ymm2, %ymm2      # ymm2 = A*p elementwise
	vextractf128 $1, %ymm2, %xmm5
	addpd   %xmm5, %xmm2
	haddpd  %xmm2, %xmm2
	addsd   %xmm2, %xmm4

	addq    $4, %rbx
	jmp     inner_loop

inner_tail:
	cmpq    %rdi, %rbx
	jge     inner_done
	vmovsd  (%r14, %rbx, 8), %xmm1
	vmovsd  (%r9,  %rbx, 8), %xmm2
	vmovsd  (%r13, %rbx, 8), %xmm0

	vfmadd231sd %xmm3, %xmm1, %xmm0
	vmovsd  %xmm0, (%r13, %rbx, 8)

	vmulsd  %xmm1, %xmm2, %xmm2
	addsd   %xmm2, %xmm4

	incq    %rbx
	jmp     inner_tail

inner_done:
	vmovsd  %xmm4, (%r8, %r10, 8)

	incq    %r10
	jmp     row_loop

epilogue:
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
