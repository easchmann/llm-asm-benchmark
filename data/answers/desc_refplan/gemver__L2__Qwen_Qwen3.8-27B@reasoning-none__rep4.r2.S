	.text
	.globl gemver
	.type gemver, @function
	.align 16

gemver:
	# Entry: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# xmm0=alpha, xmm1=beta
	# stack: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	subq $16, %rsp
	movq 32(%rsp), %r10       # w
	movq 40(%rsp), %r11       # x
	movq 48(%rsp), %rbx       # y
	movq 56(%rsp), %r12       # z
	movq %rdi, %r14           # n
	movq %rsi, %r15           # A
	movq %rdx, %r13           # u1
	movq %rcx, %rax           # v1 -> rax temporarily? No, let me use different regs
	# Actually: r13=u1, let me set up all pointers clearly:
	# r14 = n
	# r15 = A
	# r13 = u1
	# rcx = v1 (caller-saved, but I'll use it)
	# r8 = u2
	# r9 = v2
	# r10 = w
	# r11 = x
	# rbx = y
	# r12 = z
	# xmm0 = alpha, xmm1 = beta

	movq %rdx, %r13           # r13 = u1
	movq %rcx, %r12           # r12 = v1 (overwrite z! Bad)
	# I need z too. Let me use r15 for one of these.
	# Let me reassign:
	# r14 = n
	# r15 = A
	# r13 = u1
	# r12 = v1
	# r8 = u2
	# r9 = v2
	# r10 = w
	# r11 = x
	# rbx = y
	# and z? I saved z in r12 but now r12 = v1.
	# Let me not save z in a callee-saved reg, use it from stack each time or in a caller-saved reg.
	# z is only used in step 3 (x += z), so I can load it then.
	movq %rdx, %r13           # r13 = u1
	movq %rcx, %r12           # r12 = v1
	# r8 = u2, r9 = v2, r10 = w, r11 = x, rbx = y
	# n in r14, A in r15

	movq %rdx, %r13
	movq %rcx, %r12
	movq %rdx, %r13           # u1
	movq %rcx, %r12           # v1
	# OK let me just be very careful.

	# Final register assignments:
	# r14 = n
	# r15 = A
	# r13 = u1
	# r12 = v1
	# r8  = u2
	# r9  = v2
	# r10 = w
	# r11 = x
	# rbx = y
	# rax, rcx, rdx, rsi, rdi, rbp = scratch
	# xmm0 = alpha, xmm1 = beta

	movq %rdx, %r13           # u1
	movq %rcx, %r12           # v1
	movq %r8, %r8             # u2 (already)
	movq %r9, %r9             # v2 (already)
	movq 32(%rsp), %r10       # w
	movq 40(%rsp), %r11       # x
	movq 48(%rsp), %rbx       # y
	# z is at 56(%rsp), load when needed

	# n4 = n & -4
	movq %r14, %rax
	andq $-4, %rax
	movq %rax, %r15           # No, r15 = A. Let me use r15 for n4? No.
	# Let me use rcx for n4
	movq %r14, %rcx
	andq $-4, %rcx            # rcx = n4

	# ============================================================
	# STEP 1: A += u1*v1^T + u2*v2^T
	# ============================================================
	movq $0, %rax             # rax = row i
.Ls1_row:
	cmpq %r14, %rax
	je .Ls1_done

	# Base of row i in A
	movq %rax, %rdx
	imulq %r14, %rdx
	shlq $3, %rdx
	addq %r15, %rdx           # rdx = &A[i*n]

	# Broadcast u1[i] and u2[i]
	movsd (%r13,%rax,8), %xmm2
	vbroadcastsd %xmm2, %ymm2
	movsd (%r8,%rax,8), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Vector loop
	movq $0, %rsi             # rsi = col j
.Ls1_vec:
	cmpq %rcx, %rsi
	jge .Ls1_tail
	# rdx + rsi*8 = &A[i*n + j]
	vmovupd (%rdx,%rsi,8), %ymm4
	vmovupd (%r12,%rsi,8), %ymm5   # v1[j..j+3]
	vmovupd (%r9,%rsi,8), %ymm6    # v2[j..j+3]

	vmulpd %ymm5, %ymm2, %ymm7     # u1[i] * v1[j..j+3]
	vmulpd %ymm6, %ymm3, %ymm5     # u2[i] * v2[j..j+3]
	vaddpd %ymm7, %ymm4, %ymm4     # A + u1*v1
	vaddpd %ymm5, %ymm4, %ymm4     # + u2*v2
	vmovupd %ymm4, (%rdx,%rsi,8)

	addq $32, %rsi
	jmp .Ls1_vec
.Ls1_tail:
	# Scalar tail for remaining columns
	movq %rcx, %rsi           # rsi = n4
.Ls1_scalar:
	cmpq %r14, %rsi
	je .Ls1_next_row
	movsd (%rdx,%rsi,8), %xmm4
	movsd (%r12,%rsi,8), %xmm5
	mulsd (%r8,%rax,8), %xmm5   # v1[j] * u2[i]... wait, this is wrong
	# Let me redo scalar carefully:
	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movsd (%r13,%rax,8), %xmm4  # u1[i]
	movsd (%r12,%rsi,8), %xmm5  # v1[j]
	mulsd %xmm4, %xmm5           # u1[i]*v1[j]
	movsd (%r8,%rax,8), %xmm6   # u2[i]
	movsd (%r9,%rsi,8), %xmm7   # v2[j]
	mulsd %xmm6, %xmm7           # u2[i]*v2[j]
	addsd %xmm7, %xmm5            # sum
	movsd (%rdx,%rsi,8), %xmm4   # A[i][j]
	addsd %xmm5, %xmm4
	movsd %xmm4, (%rdx,%rsi,8)
	addq $8, %rsi
	jmp .Ls1_scalar

.Ls1_next_row:
	addq $1, %rax
	jmp .Ls1_row
.Ls1_done:

	# ============================================================
	# STEP 2: x += beta * A^T * y
	# ============================================================
	movq $0, %rax             # rax = row r of A
.Ls2_row:
	cmpq %r14, %rax
	je .Ls2_done

	# t = beta * y[r], broadcast
	movsd (%rbx,%rax,8), %xmm2
	mulsd %xmm1, %xmm2        # beta * y[r]
	vbroadcastsd %xmm2, %ymm2

	# rdx = &A[r*n]
	movq %rax, %rdx
	imulq %r14, %rdx
	shlq $3, %rdx
	addq %r15, %rdx

	# Vector loop
	movq $0, %rsi             # rsi = col c
.Ls2_vec:
	cmpq %rcx, %rsi
	jge .Ls2_tail
	vmovupd (%rdx,%rsi,8), %ymm4   # A[r][c..c+3]
	vmulpd %ymm4, %ymm2, %ymm4     # t * A[r][c..c+3]
	vmovupd (%r11,%rsi,8), %ymm5   # x[c..c+3]
	vaddpd %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%r11,%rsi,8)
	addq $32, %rsi
	jmp .Ls2_vec
.Ls2_tail:
	movq %rcx, %rsi
.Ls2_scalar:
	cmpq %r14, %rsi
	je .Ls2_next_row
	movsd (%rdx,%rsi,8), %xmm4
	movsd (%rbx,%rax,8), %xmm5
	mulsd %xmm1, %xmm5
	mulsd %xmm5, %xmm4
	movsd (%r11,%rsi,8), %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, (%r11,%rsi,8)
	addq $8, %rsi
	jmp .Ls2_scalar
.Ls2_next_row:
	addq $1, %rax
	jmp .Ls2_row
.Ls2_done:

	# ============================================================
	# STEP 3: x += z
	# ============================================================
	movq 56(%rsp), %r12       # r12 = z (reload, was v1 before)
	movq $0, %rax
.Ls3_vec:
	cmpq %rcx, %rax
	jge .Ls3_tail
	vmovupd (%r11,%rax,8), %ymm4
	vmovupd (%r12,%rax,8), %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rax,8)
	addq $32, %rax
	jmp .Ls3_vec
.Ls3_tail:
	movq %rcx, %rax
.Ls3_scalar:
	cmpq %r14, %rax
	je .Ls3_done
	movsd (%r11,%rax,8), %xmm4
	movsd (%r12,%rax,8), %xmm5
	addsd %xmm5, %xmm4
	movsd %xmm4, (%r11,%rax,8)
	addq $8, %rax
	jmp .Ls3_scalar
.Ls3_done:

	# ============================================================
	# STEP 4: w += alpha * A * x
	# ============================================================
	movq $0, %rax             # rax = row i
.Ls4_row:
	cmpq %r14, %rax
	je .Ls4_done

	# rdx = &A[i*n]
	movq %rax, %rdx
	imulq %r14, %rdx
	shlq $3, %rdx
	addq %r15, %rdx

	# Compute dot product of A row i with x
	movsd $0.0, %xmm4         # accumulator
	movq $0, %rsi
.Ls4_vec:
	cmpq %rcx, %rsi
	jge .Ls4_scalar
	vmovupd (%rdx,%rsi,8), %ymm5
	vmovupd (%r11,%rsi,8), %ymm6
	vmulpd %ymm5, %ymm6, %ymm7
	haddpd %ymm7, %ymm7, %ymm7
	haddpd %ymm7, %ymm7, %ymm7
	movsd %ymm7, %xmm7        # extract low double
	addsd %xmm7, %xmm4
	addq $32, %rsi
	jmp .Ls4_vec
.Ls4_scalar:
	movq %rcx, %rsi
.Ls4_scalar_loop:
	cmpq %r14, %rsi
	je .Ls4_accumulate
	movsd (%rdx,%rsi,8), %xmm5
	movsd (%r11,%rsi,8), %xmm6
	mulsd %xmm5, %xmm6
	addsd %xmm6, %xmm4
	addq $8, %rsi
	jmp .Ls4_scalar_loop
.Ls4_accumulate:
	# w[i] += alpha * dot
	mulsd %xmm0, %xmm4
	movsd (%r10,%rax,8), %xmm5
	addsd %xmm4, %xmm5
	movsd %xmm5, (%r10,%rax,8)
	addq $1, %rax
	jmp .Ls4_row
.Ls4_done:

	# Epilogue
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	vzeroupper
	ret
