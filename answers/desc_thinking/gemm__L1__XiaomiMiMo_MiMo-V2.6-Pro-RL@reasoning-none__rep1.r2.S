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
	# stack alignment: entry rsp%16 == 8, after 6 pushes rsp%16 == 8
	subq $8, %rsp

	# Arguments (System V AMD64):
	# rdi = ni, rsi = nj, rdx = nk
	# xmm0 = alpha, xmm1 = beta
	# rcx = C, r8 = A, r9 = B

	movq %rcx, %r13        # r13 = C
	movq %r8, %r14         # r14 = A
	movq %r9, %r15         # r15 = B

	# Save alpha and beta (mixed register/any) by spilling to stack and
	# reloading as memory-operand broadcast source.
	movsd %xmm0, (%rsp)        # alpha on stack
	movsd %xmm1, 8(%rsp)       # beta on stack ... adjust: we only allocated 8 bytes
	addq $8, %rsp              # revert that: instead use red zone

	# Simpler: use the red zone for scalar spills (no callers below us).
	subq $8, %rsp              # undo previous add (keep 8-byte alloc)
	# layout: 0(%rsp) = alpha, we need beta too -> use red zone at -8(%rsp)

	movsd %xmm0, (%rsp)        # alpha
	movsd %xmm1, -8(%rsp)      # beta (red zone, safe)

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

	# --- Phase 1: C[i][j] *= beta ---
	vbroadcastsd -8(%rsp), %ymm2   # ymm2 = beta
	xorq %r11, %r11
scale_loop:
	movq %rsi, %rcx
	subq %r11, %rcx
	cmpq $4, %rcx
	jl scale_tail

	vmovupd (%rbp, %r11, 8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rbp, %r11, 8)
	addq $4, %r11
	jmp scale_loop

scale_tail:
	testq %rcx, %rcx
	jz scale_done
scale_tail_loop:
	movsd (%rbp, %r11, 8), %xmm3
	vmulsd -8(%rsp), %xmm3, %xmm3
	movsd %xmm3, (%rbp, %r11, 8)
	addq $1, %r11
	decq %rcx
	jnz scale_tail_loop
scale_done:

	# --- Phase 2: C[i][j] += alpha * A[i][k] * B[k][j] ---
	movq %r15, %r12        # r12 = &B[0][0]
	xorq %r8, %r8          # r8 = k
k_loop:
	cmpq %rdx, %r8
	jge k_done

	movsd (%rbx, %r8, 8), %xmm3
	vmulsd (%rsp), %xmm3, %xmm3    # xmm3 = alpha * A[i][k]
	vbroadcastsd %xmm3, %ymm3      # broadcast

	xorq %r11, %r11
jloop_start:
	movq %rsi, %rcx
	subq %r11, %rcx
	cmpq $4, %rcx
	jl jloop_tail

	vmovupd (%r12, %r11, 8), %ymm4
	vmovupd (%rbp, %r11, 8), %ymm5
	vfmadd231pd %ymm3, %ymm4, %ymm5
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
	movsd %xmm5, (%rbp, %r11, 8)
	addq $1, %r11
	decq %rcx
	jnz jloop_tail_loop
jloop_done:

	addq %rsi, %r12        # advance B to next row
	incq %r8
	jmp k_loop

k_done:

	incq %r10
	jmp i_loop

.done:
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size gemm, .-gemm
