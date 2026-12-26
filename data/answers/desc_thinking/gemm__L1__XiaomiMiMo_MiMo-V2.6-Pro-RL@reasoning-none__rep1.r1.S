	.text
	.globl gemm
	.type gemm, @function
gemm:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments (System V AMD64):
	# rdi = ni, rsi = nj, rdx = nk
	# xmm0 = alpha, xmm1 = beta
	# rcx = C, r8 = A, r9 = B

	movq %rcx, %r13        # r13 = C
	movq %r8, %r14         # r14 = A
	movq %r9, %r15         # r15 = B

	# Keep alpha/beta in low xmm registers, we'll broadcast when needed.
	# Save alpha in xmm12, beta in xmm13 for later broadcasting.
	vmovsd %xmm0, %xmm12   # alpha (low double)
	vmovsd %xmm1, %xmm13   # beta (low double)

	xorq %r10, %r10        # r10 = i
i_loop:
	cmpq %rdi, %r10
	jge .done

	# Base pointer for C[i][0]
	movq %r10, %rax
	imulq %rsi, %rax       # rax = i * nj
	leaq (%r13, %rax, 8), %rbp   # rbp = &C[i][0]

	# Base pointer for A[i][0]
	movq %r10, %rax
	imulq %rdx, %rax       # rax = i * nk
	leaq (%r14, %rax, 8), %rbx   # rbx = &A[i][0]

	# --- Phase 1: C[i][j] *= beta for j = 0..nj-1 ---
	vbroadcastsd %xmm13, %ymm2   # ymm2 = beta
	xorq %r11, %r11              # r11 = j
scale_loop:
	movq %rsi, %rcx
	subq %r11, %rcx              # rcx = nj - j
	cmpq $4, %rcx
	jl scale_tail

	# Vector: 4 doubles
	vmovupd (%rbp, %r11, 8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rbp, %r11, 8)
	addq $4, %r11
	jmp scale_loop

scale_tail:
	testq %rcx, %rcx
	jz scale_done
	# Scalar tail
scale_tail_loop:
	movsd (%rbp, %r11, 8), %xmm3
	vmulsd %xmm13, %xmm3, %xmm3
	vmovsd %xmm3, (%rbp, %r11, 8)
	addq $1, %r11
	decq %rcx
	jnz scale_tail_loop
scale_done:

	# --- Phase 2: C[i][j] += alpha * A[i][k] * B[k][j] for k = 0..nk-1 ---
	movq %r15, %r12        # r12 = &B[0][0] (will track row k)
	xorq %r8, %r8          # r8 = k
k_loop:
	cmpq %rdx, %r8
	jge k_done

	# Load A[i][k]
	vmovsd (%rbx, %r8, 8), %xmm3
	vmulsd %xmm12, %xmm3, %xmm3   # xmm3 = alpha * A[i][k]
	vbroadcastsd %xmm3, %ymm3     # ymm3 = alpha * A[i][k] (broadcast)

	# Now update C[i][j] += ymm3 * B[k][j]
	xorq %r11, %r11        # r11 = j
	jloop_start:
	# Check remaining
	movq %rsi, %rcx
	subq %r11, %rcx
	cmpq $4, %rcx
	jl jloop_tail

	# Vector: 4 doubles
	vmovupd (%r12, %r11, 8), %ymm4    # B[k][j..j+3]
	vmovupd (%rbp, %r11, 8), %ymm5    # C[i][j..j+3]
	vfmadd231pd %ymm3, %ymm4, %ymm5  # ymm5 += ymm3 * ymm4
	vmovupd %ymm5, (%rbp, %r11, 8)
	addq $4, %r11
	jmp jloop_start

jloop_tail:
	testq %rcx, %rcx
	jz jloop_done
jloop_tail_loop:
	movsd (%r12, %r11, 8), %xmm4
	movsd (%rbp, %r11, 8), %xmm5
	vfmadd231sd %xmm3, %xmm4, %xmm5
	vmovsd %xmm5, (%rbp, %r11, 8)
	addq $1, %r11
	decq %rcx
	jnz jloop_tail_loop
jloop_done:

	# Advance B to next row
	addq %rsi, %r12        # r12 += nj (points to B[k+1][0])
	incq %r8
	jmp k_loop

k_done:

	incq %r10
	jmp i_loop

.done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size gemm, .-gemm
