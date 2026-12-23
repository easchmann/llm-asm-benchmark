	.text
	.globl trmm
	.type trmm, @function

trmm:
	# SysV ABI: rdi=m, rsi=n, xmm0=alpha, rdx=A, r8=B
	# Callee-saved: rbx, r12-r15

	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %rbx

	# Load arguments
	movq    %rdi, %r12              # r12 = m
	movq    %rsi, %r13              # r13 = n
	movq    %rdx, %r14              # r14 = A base
	movq    %r8,  %r15              # r15 = B base

	# Precompute strides in bytes
	movq    %r12, %rax
	salq    $3, %rax
	movq    %rax, %r11              # r11 = strideA = m*8
	movq    %r13, %rax
	salq    $3, %rax
	movq    %rax, %rbx              # rbx = strideB = n*8

	# alpha in xmm1 (we'll use SSE2 scalar for alpha multiply, or broadcast for vector)
	# Keep alpha in xmm1 for scalar, and we'll broadcast to ymm when needed
	movsd   %xmm0, %xmm1

	# Outer loop: i from 0 to m-1
	movq    $0, %r9                  # r9 = i

.Louter:
	# base_B_i = B + i*n*8
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10       # r10 = &B[i][0]

	# If i == m-1, skip k-loop
	cmpq    %r12, %r9
	je      .Lscale

	# k from i+1 to m-1
	movq    %r9, %r8
	addq    $1, %r8                  # r8 = k, starts at i+1

.Lk_loop:
	cmpq    %r12, %r8
	jge     .Lscale

	# a_ki = A[k*m + i]
	movq    %r8, %rax
	imulq   %r12, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %rax
	movsd   (%rax), %xmm2            # xmm2 = a_ki

	# b_k_ptr = B + k*n*8
	movq    %r8, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rcx       # rcx = &B[k][0]

	# j-loop: B[i][j] += a_ki * B[k][j] for j=0..n-1
	movq    %r13, %rax
	movq    %rax, %rdx               # rdx = n, loop bound
	movq    $0, %rsi                 # rsi = j

.Lj_loop:
	cmpq    %rdx, %rsi
	jge     .Lk_next

	# offset = j*8
	movq    %rsi, %rax
	salq    $3, %rax

	leaq    (%r10, %rax), %rax       # &B[i][j]
	leaq    (%rcx, %rax), %rbx       # &B[k][j] -- wait, rbx is strideB!
	# Oops, rbx holds strideB. Let me use a different register.
	# Use r15? No, r15 is B base. Let me use a temporary.
	# Actually, I should save the B_k pointer properly.
	# Let me redo: use r15 for B_k base? No.
	# Let me use a different approach: compute both addresses using r10 and rcx.
	# r10 = B_i base, rcx = B_k base
	# address B[i][j] = r10 + j*8
	# address B[k][j] = rcx + j*8

	leaq    (%r10, %rax), %r11       # &B[i][j]  (r11 is scratch)
	leaq    (%rcx, %rax), %rax       # &B[k][j]

	movsd   (%r11), %xmm0            # B[i][j]
	movsd   (%rax), %xmm3            # B[k][j]
	mulsd   %xmm2, %xmm3             # B[k][j] * a_ki
	addsd   %xmm3, %xmm0             # B[i][j] + a_ki*B[k][j]
	movsd   %xmm0, (%r11)            # store back

	addq    $1, %rsi
	jmp     .Lj_loop

.Lk_next:
	addq    $1, %r8
	cmpq    %r12, %r8
	jb      .Lk_loop

.Lscale:
	# Scale row i by alpha: B[i][j] *= alpha
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10       # r10 = &B[i][0]

	movq    %r13, %rax
	movq    %rax, %rdx               # rdx = n
	movq    $0, %rsi                 # rsi = j

.Lscale_loop:
	cmpq    %rdx, %rsi
	jge     .Louter_next

	movq    %rsi, %rax
	salq    $3, %rax
	leaq    (%r10, %rax), %rax       # &B[i][j]

	movsd   (%rax), %xmm0
	mulsd   %xmm1, %xmm0
	movsd   %xmm0, (%rax)

	addq    $1, %rsi
	jmp     .Lscale_loop

.Louter_next:
	addq    $1, %r9
	cmpq    %r12, %r9
	jb      .Louter

	# Epilogue
	popq    %rbx
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
