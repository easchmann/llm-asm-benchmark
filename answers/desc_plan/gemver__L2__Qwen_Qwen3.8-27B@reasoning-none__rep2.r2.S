	.section .text
	.globl gemver
	.type gemver, @function
	.size gemver, .-gemver

gemver:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments:
	# rdi = n
	# xmm0 = alpha, xmm1 = beta
	# rdx = A, rcx = u1, r8 = v1, r9 = u2
	# stack: [orig_rsp+0]=v2, +8=w, +16=x, +24=y, +32=z

	movq %rdi, %r12          # r12 = n
	vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha
	vbroadcastsd %xmm1, %ymm1   # ymm1 = beta
	movq %rdx, %r13          # r13 = A
	movq %rcx, %r14          # r14 = u1
	movq %r8, %r15           # r15 = v1
	movq %r9, %rbx           # rbx = u2
	movq -8(%rbp), %r11      # r11 = v2
	movq (%rbp), %r10        # r10 = w
	movq 8(%rbp), %r9         # r9  = x
	movq 16(%rbp), %r8        # r8  = y
	movq 24(%rbp), %rcx       # rcx = z

	# ------------------------------------------------------------------
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# ------------------------------------------------------------------
	movq $0, %rax            # i = 0
.Lstep1_outer:
	cmpq %r12, %rax
	je .Lstep1_done

	# Load u1[i] and u2[i]
	movq %rax, %rsi
	shlq $3, %rsi
	addq %r14, %rsi
	vbroadcastsd (%rsi), %ymm2   # ymm2 = u1[i]

	movq %rax, %rsi
	shlq $3, %rsi
	addq %rbx, %rsi
	vbroadcastsd (%rsi), %ymm3   # ymm3 = u2[i]

	# Inner loop: j from 0 to n-1, step 4
	movq $0, %rdx            # j = 0
	movq %r12, %rcx          # n
.Lstep1_inner:
	cmpq %rcx, %rdx
	jge .Lstep1_inner_done

	movq %rcx, %rsi
	subq %rdx, %rsi
	cmpq $4, %rsi
	jl .Lstep1_inner_tail

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r15, %rsi
	vmovupd (%rsi), %ymm4    # v1[j..j+3]

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r11, %rsi
	vmovupd (%rsi), %ymm5    # v2[j..j+3]

	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rdx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	vmovupd (%rsi), %ymm6    # A[i*n+j..j+3]

	vfmadd132pd %ymm4, %ymm2, %ymm6
	vfmadd132pd %ymm5, %ymm3, %ymm6
	vmovupd %ymm6, (%rsi)

	addq $4, %rdx
	jmp .Lstep1_inner

.Lstep1_inner_tail:
	cmpq %rcx, %rdx
	jge .Lstep1_inner_done
	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r15, %rsi
	movsd (%rsi), %xmm4

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r11, %rsi
	movsd (%rsi), %xmm5

	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rdx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm6

	vmulsd %xmm4, %xmm2, %xmm4
	vmulsd %xmm5, %xmm3, %xmm5
	vaddsd %xmm4, %xmm5, %xmm5
	vaddsd %xmm5, %xmm6, %xmm6
	movsd %xmm6, (%rsi)

	addq $1, %rdx
	jmp .Lstep1_inner_tail

.Lstep1_inner_done:
	addq $1, %rax
	jmp .Lstep1_outer
.Lstep1_done:

	# ------------------------------------------------------------------
	# Step 2: x = x + beta * A^T * y + z
	# ------------------------------------------------------------------
	movq $0, %rax
.Lstep2_outer:
	cmpq %r12, %rax
	je .Lstep2_done

	movq %r12, %rsi
	subq %rax, %rsi
	cmpq $4, %rsi
	jl .Lstep2_tail

	vxorpd %ymm2, %ymm2, %ymm2
	movq $0, %rdx
.Lstep2_inner:
	cmpq %r12, %rdx
	jge .Lstep2_inner_done

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r8, %rsi
	vbroadcastsd (%rsi), %ymm3

	movq %r12, %rsi
	imulq %rdx, %rsi
	addq %rax, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	vmovupd (%rsi), %ymm4

	vfmadd231pd %ymm4, %ymm3, %ymm2
	addq $1, %rdx
	jmp .Lstep2_inner
.Lstep2_inner_done:

	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	vmovupd (%rdx), %ymm5

	movq %rax, %rdx
	shlq $3, %rdx
	addq %rcx, %rdx
	vmovupd (%rdx), %ymm6

	vmulpd %ymm2, %ymm1, %ymm5
	vaddpd %ymm5, %ymm5, %ymm5  # placeholder, will redo
	# Actually: x_new = x + beta*acc + z
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	vmovupd (%rdx), %ymm7
	vmulpd %ymm2, %ymm1, %ymm5   # ymm5 = beta * acc
	vaddpd %ymm5, %ymm7, %ymm5   # ymm5 = x + beta*acc
	vaddpd %ymm6, %ymm5, %ymm5   # ymm5 = x + beta*acc + z
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	vmovupd %ymm5, (%rdx)

	addq $4, %rax
	jmp .Lstep2_outer

.Lstep2_tail:
	cmpq %r12, %rax
	je .Lstep2_done
	vxorpd %xmm2, %xmm2, %xmm2
	movq $0, %rdx
.Lstep2_tail_inner:
	cmpq %r12, %rdx
	jge .Lstep2_tail_inner_done

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r8, %rsi
	movsd (%rsi), %xmm3

	movq %r12, %rsi
	imulq %rdx, %rsi
	addq %rax, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm4

	vfmaddsd %xmm4, %xmm3, %xmm2
	addq $1, %rdx
	jmp .Lstep2_tail_inner
.Lstep2_tail_inner_done:

	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	movsd (%rdx), %xmm5

	movq %rax, %rdx
	shlq $3, %rdx
	addq %rcx, %rdx
	movsd (%rdx), %xmm6

	vmulsd %xmm2, %xmm1, %xmm5
	vaddsd %xmm5, %xmm5, %xmm5  # placeholder
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	movsd (%rdx), %xmm7
	vmulsd %xmm2, %xmm1, %xmm5
	vaddsd %xmm5, %xmm7, %xmm5
	vaddsd %xmm6, %xmm5, %xmm5
	movq %rax, %rdx
	shlq $3, %rdx
	addq %r9, %rdx
	movsd %xmm5, (%rdx)

	addq $1, %rax
	jmp .Lstep2_tail
.Lstep2_done:

	# ------------------------------------------------------------------
	# Step 3: w = w + alpha * A * x
	# ------------------------------------------------------------------
	movq $0, %rax
.Lstep3_outer:
	cmpq %r12, %rax
	je .Lstep3_done

	vxorpd %ymm2, %ymm2, %ymm2
	movq $0, %rdx
.Lstep3_inner:
	cmpq %r12, %rdx
	jge .Lstep3_inner_done

	movq %r12, %rsi
	subq %rdx, %rsi
	cmpq $4, %rsi
	jl .Lstep3_inner_tail

	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rdx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	vmovupd (%rsi), %ymm3

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r9, %rsi
	vmovupd (%rsi), %ymm4

	vfmadd231pd %ymm3, %ymm4, %ymm2
	addq $4, %rdx
	jmp .Lstep3_inner

.Lstep3_inner_tail:
	cmpq %r12, %rdx
	jge .Lstep3_inner_done
	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rdx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm3

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r9, %rsi
	movsd (%rsi), %xmm4

	vfmaddsd %xmm3, %xmm4, %xmm2
	addq $1, %rdx
	jmp .Lstep3_inner
.Lstep3_inner_done:

	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm4
	vaddpd %xmm3, %xmm4, %xmm4
	vshufpd $1, %xmm4, %xmm4, %xmm4
	vaddpd %xmm4, %xmm4, %xmm4

	movq %rax, %rdx
	shlq $3, %rdx
	addq %r10, %rdx
	movsd (%rdx), %xmm5

	vmulsd %xmm4, %xmm0, %xmm6
	vaddsd %xmm6, %xmm5, %xmm5
	movsd %xmm5, (%rdx)

	addq $1, %rax
	jmp .Lstep3_outer
.Lstep3_done:

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemver, .-gemver
