	.section .text
	.globl gemver
	.type gemver, @function

gemver:
	# Save all callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r16
	pushq %r17

	# Arguments (System V ABI):
	# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# xmm0 = alpha, xmm1 = beta
	# w, x, y, z are on the stack: originally at 8, 16, 24, 32(%rsp)
	# After 7 pushes (56 bytes), they are at 64, 72, 80, 88(%rsp)

	movq %rdi, %r17          # r17 = n
	movsd %xmm0, %xmm4       # save alpha in xmm4
	movsd %xmm1, %xmm5       # save beta in xmm5

	movq 64(%rsp),  %r10     # w  (r10 is caller-saved but we save/restore)
	movq 72(%rsp),  %r11     # x  (r11 is caller-saved but we save/restore)
	movq 80(%rsp),  %rbx     # y
	movq 88(%rsp),  %r12     # z

	movq %rsi, %r13          # r13 = A
	movq %rdx, %r14          # r14 = u1
	movq %rcx, %r15          # r15 = v1
	movq %r8,  %r16          # r16 = u2
	movq %r9,  %rax          # rax = v2

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq $0, %r8
.L1_outer:
	movq %r8, %rdx
	shlq $3, %rdx
	movsd (%r14, %rdx), %xmm0   # u1[i]
	movsd (%r16, %rdx), %xmm1   # u2[i]
	vbroadcastsd %xmm0, %ymm2
	vbroadcastsd %xmm1, %ymm3

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx, 8), %rsi      # pointer to A[i][0]

	movq %r15, %r9                 # v1 pointer
	movq %rax, %rcx                # v2 pointer

	movq %r17, %rdx
	andq $-4, %rdx
	shlq $3, %rdx
	lea (%rsi, %rdx), %rax         # end pointer for vector part

.L1_vec:
	cmpq %rax, %rsi
	jae .L1_tail

	vmovupd (%r9), %ymm4
	vmovupd (%rcx), %ymm5
	vmovupd (%rsi), %ymm6
	vmulpd %ymm2, %ymm4, %ymm4
	vmulpd %ymm3, %ymm5, %ymm5
	vaddpd %ymm4, %ymm6, %ymm6
	vaddpd %ymm5, %ymm6, %ymm6
	vmovupd %ymm6, (%rsi)

	addq $32, %r9
	addq $32, %rcx
	addq $32, %rsi
	jmp .L1_vec

.L1_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9                 # number of remaining elements (in doubles)
	movq $0, %rax

.L1_tail_loop:
	testq %r9, %r9
	je .L1_tail_done

	movsd (%r9), %xmm4
	movsd (%rcx), %xmm5
	vmulsd %xmm0, %xmm4, %xmm4
	vmulsd %xmm1, %xmm5, %xmm5
	vaddsd %xmm4, %xmm5, %xmm4

	movq %r8, %rdx
	imulq %r17, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	addq %r13, %rdx
	movsd (%rdx), %xmm6
	vaddsd %xmm4, %xmm6, %xmm6
	movsd %xmm6, (%rdx)

	addq $8, %r9
	addq $8, %rcx
	addq $1, %rax
	jmp .L1_tail_loop

.L1_tail_done:
	addq $1, %r8
	cmpq %r17, %r8
	jb .L1_outer

	# Step 2: x[c] += beta * y[r] * A[r][c] for all r, c
	movq $0, %r8
.L2_outer:
	movsd (%rbx, %r8, 8), %xmm0
	vmulsd %xmm5, %xmm0, %xmm0    # beta * y[r]
	vbroadcastsd %xmm0, %ymm2

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx, 8), %rsi     # pointer to A[r][0]
	movq %r11, %rdx               # x pointer

	movq %r17, %rax
	andq $-4, %rax
	shlq $3, %rax
	lea (%rsi, %rax), %rax        # end pointer for vector part

.L2_vec:
	cmpq %rax, %rsi
	jae .L2_tail

	vmovupd (%rsi), %ymm3
	vmovupd (%rdx), %ymm4
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rdx)

	addq $32, %rsi
	addq $32, %rdx
	jmp .L2_vec

.L2_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9

.L2_tail_loop:
	testq %r9, %r9
	je .L2_tail_done

	movsd (%rsi), %xmm3
	movsd (%rdx), %xmm4
	vmulsd %xmm0, %xmm3, %xmm3
	vaddsd %xmm3, %xmm4, %xmm4
	movsd %xmm4, (%rdx)

	addq $8, %rsi
	addq $8, %rdx
	jmp .L2_tail_loop

.L2_tail_done:
	addq $1, %r8
	cmpq %r17, %r8
	jb .L2_outer

	# Step 3: x[c] += z[c]
	movq %r11, %rsi               # x pointer
	movq %r12, %rdx               # z pointer

	movq %r17, %rax
	andq $-4, %rax
	shlq $3, %rax
	lea (%rsi, %rax), %rax        # end pointer

.L3_vec:
	cmpq %rax, %rsi
	jae .L3_tail

	vmovupd (%rsi), %ymm2
	vmovupd (%rdx), %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)

	addq $32, %rsi
	addq $32, %rdx
	jmp .L3_vec

.L3_tail:
	movq %r17, %rax
	andq $-4, %rax
	movq %r17, %r9
	subq %rax, %r9

.L3_tail_loop:
	testq %r9, %r9
	je .L3_done

	movsd (%rsi), %xmm0
	movsd (%rdx), %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	movsd %xmm0, (%rsi)

	addq $8, %rsi
	addq $8, %rdx
	jmp .L3_tail_loop

.L3_done:
	# Step 4: w[i] += alpha * dot(A[i], x)
	movq $0, %r8
.L4_outer:
	vxorpd %ymm0, %ymm0, %ymm0    # accumulator

	movq %r17, %rdx
	imulq %r8, %rdx
	lea (%r13, %rdx, 8), %rsi     # pointer to A[i][0]
	movq %r11, %rdx               # x pointer

	movq %r17, %rax
	andq $-4, %rax
	shlq $3, %rax
	lea (%rsi, %rax), %rax        # end pointer

.L4_vec:
	cmpq %rax, %rsi
	jae .L4_tail

	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm4, %ymm5, %ymm5
	vaddpd %ymm5, %ymm0, %ymm0

	addq $32, %rsi
	addq $32, %rdx
	jmp .L4_vec

.L4_tail:
	movq %r17, %rdx
	andq $-4, %rdx
	movq %r17, %r9
	subq %rdx, %r9

.L4_tail_loop:
	testq %r9, %r9
	je .L4_tail_done

	movsd (%rsi), %xmm4
	movsd (%rdx), %xmm5
	vmulsd %xmm4, %xmm5, %xmm5
	vaddsd %xmm5, %ymm0, %ymm0

	addq $8, %rsi
	addq $8, %rdx
	jmp .L4_tail_loop

.L4_tail_done:
	# Reduce ymm0 to a scalar: sum all 4 lanes
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	# w[i] += alpha * dot
	vmulsd %xmm4, %xmm0, %xmm0
	movsd (%r10, %r8, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	movsd %xmm1, (%r10, %r8, 8)

	addq $1, %r8
	cmpq %r17, %r8
	jb .L4_outer

	vzeroupper
	popq %r17
	popq %r16
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
