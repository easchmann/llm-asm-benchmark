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
	subq $16, %rsp

	# System V AMD64 args:
	#   rdi = ni, rsi = nj, rdx = nk
	#   xmm0 = alpha, xmm1 = beta
	#   rcx = C, r8 = A, r9 = B
	movq %rcx, %r13          # r13 = C
	movq %r8,  %rbp          # rbp = A
	movq %r9,  %r11          # r11 = B (fixed base)
	movq %rdi, %rbx          # rbx = ni
	movq %rsi, %r12          # r12 = nj
	movq %rdx, %r15          # r15 = nk

	movsd %xmm0, (%rsp)      # alpha
	movsd %xmm1, 8(%rsp)     # beta

	xorl %r10d, %r10d        # i = 0
.Li:
	cmpq %rbx, %r10
	jge .Ldone

	# r14 = &C[i][0] = C + i*nj*8 (byte offset via scale 8)
	movq %r10, %rax
	imulq %r12, %rax
	leaq (%r13, %rax, 8), %r14

	# r8 = &A[i][0] = A + i*nk*8
	movq %r10, %rax
	imulq %r15, %rax
	leaq (%rbp, %rax, 8), %r8

	# ---- Phase 1: C[i][:] *= beta ----
	vbroadcastsd 8(%rsp), %ymm12
	xorl %ecx, %ecx
.Lsv:
	movq %r12, %rax
	subq %rcx, %rax
	cmpq $4, %rax
	jl .Lst
	vmovupd (%r14, %rcx, 8), %ymm0
	vmulpd %ymm12, %ymm0, %ymm0
	vmovupd %ymm0, (%r14, %rcx, 8)
	addq $4, %rcx
	jmp .Lsv
.Lst:
	testq %rax, %rax
	jz .Lsd
.Lstl:
	movsd (%r14, %rcx, 8), %xmm0
	mulsd 8(%rsp), %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	incq %rcx
	decq %rax
	jnz .Lstl
.Lsd:

	# ---- Phase 2: C[i][:] += sum_k (alpha*A[i][k]) * B[k][:] ----
	movq %r11, %r9          # r9 = current B row ptr, advances by nj*8 per k
	xorl %edx, %edx         # k = 0
.Lk:
	cmpq %r15, %rdx
	jge .Lkdone

	movsd (%r8, %rdx, 8), %xmm0    # A[i][k]
	mulsd (%rsp), %xmm0            # a = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm10     # ymm10 = (a,a,a,a)

	xorl %ecx, %ecx
.Lj:
	movq %r12, %rax
	subq %rcx, %rax
	cmpq $4, %rax
	jl .Ljt
	vmovupd (%r14, %rcx, 8), %ymm0    # C
	vmovupd (%r9 , %rcx, 8), %ymm1    # B
	vmulpd %ymm10, %ymm1, %ymm1       # a*B
	vaddpd %ymm1, %ymm0, %ymm0        # C + a*B
	vmovupd %ymm0, (%r14, %rcx, 8)
	addq $4, %rcx
	jmp .Lj
.Ljt:
	testq %rax, %rax
	jz .Ljd
	movsd (%r14, %rcx, 8), %xmm0
	movsd (%r9 , %rcx, 8), %xmm1
	mulsd %xmm10, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	incq %rcx
	decq %rax
	jnz .Ljt
.Ljd:

	# advance to next row of B: +nj elements = +nj*8 bytes
	leaq (%r9, %r12, 8), %r9
	incq %rdx
	jmp .Lk
.Lkdone:

	incq %r10
	jmp .Li

.Ldone:
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
