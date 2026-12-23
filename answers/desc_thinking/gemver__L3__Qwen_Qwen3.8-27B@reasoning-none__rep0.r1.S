	.text
	.globl gemver
	.type gemver, @function

# gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
# System V:
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8 = u2
# r9 = v2
# [rsp+8] = w
# [rsp+16] = x
# [rsp+24] = y
# [rsp+32] = z

gemver:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %rax
	# Save inputs before they're clobbered
	movq %rdi, %r12      # r12 = n
	movq %rcx, %r13      # r13 = v1
	movq %r8, %r14       # r14 = u2
	movq %r9, %r15       # r15 = v2
	movq %rdx, %r10      # r10 = u1
	# rsi = A
	# Load stack args (after prologue)
	movq 8(%rbp), %r11   # r11 = w
	# x, y, z from stack
	movq 16(%rbp), %rax   # temp, will reload properly
	# Actually, let's reload stack args with correct offsets
	# After push rbp, push rbx, r12-r15, r10-r11, rax (10 pushes + rbp), 
	# original [rsp] is now at rbp, [rsp+8] is w, etc.
	# Let me recount: 
	# push rbp -> rsp = rbp_orig - 8
	# push rbx -> -16
	# push r12 -> -24
	# push r13 -> -32
	# push r14 -> -40
	# push r15 -> -48
	# push r10 -> -56
	# push r11 -> -64
	# push rax -> -72
	# So original [rsp] (w) is at rbp + 8? No.
	# rbp = original rsp
	# w was at original [rsp+8]... wait no.
	# Before call: 
	#   [rsp] = return address? No, this is a function.
	# System V: args are in registers. Stack has nothing for first 6 args.
	# 7th arg w is at [rsp+8] on entry? No.
	# Actually in System V, the 7th argument is at [rsp+8] on function entry (after return address is pushed by call).
	# Wait no: the return address is at [rsp], 7th arg at [rsp+8].
	# Let me re-examine: on entry to gemver:
	# [rsp] = return address
	# [rsp+8] = w
	# [rsp+16] = x
	# [rsp+24] = y
	# [rsp+32] = z
	# After push rbp: rsp decreases by 8
	# After 9 more pushes (rbx, r12-r15, r10-r11, rax): rsp decreases by 72
	# So w is at rbp+8? Let me think differently.
	# rbp = value of rsp before any pushes (i.e., pointing to return address)
	# w is at rbp+8, x at rbp+16, y at rbp+24, z at rbp+32

	# Let me restart the stack loading properly
	# Reload all stack pointers
	movq 8(%rbp), %r11      # r11 = w
	movq 16(%rbp), %rax     # %rax = x (temp, will use %rax for x)
	# Actually, let's use different registers. Let me use %r8 for x.
	# But r8 is u2 which is now in r14. Let me use %r8.
	movq 16(%rbp), %r8      # r8 = x
	movq 24(%rbp), %r9       # r9 = y
	movq 32(%rbp), %rax      # rax = z (temp, will use %rax for z? No, rax is free)
	# Let me use: r10=u1, r11=w, r8=x, r9=y, rax=z
	# But rax is being used. Let me just keep z in rax.
	
	cmpq $0, %r12
	jle .Ldone

	# === Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ===
	# r12 = n, rsi = A, r10 = u1, r13 = v1, r14 = u2, r15 = v2

	movq $0, %r10_tmp? 
	# Can't do that. Let me use a counter in a register.
	# I need to save r10 (u1). Let me use rax as temp where possible.
	# Actually r10 = u1, I need to keep it. Let me use rcx for loop var.
	# rcx is free (was v1, now in r13).
	
	movq $0, %rcx           # rcx = i
.Louter_loop:
	cmpq %r12, %rcx
	jge .Lafter_outer

	# Save u1[i] and u2[i]
	movq %rcx, %rax
	sall $3, %rax           # rax = i*8
	movsd 0(%r10, %rax, 1), %xmm2   # xmm2 = u1[i]
	movsd 0(%r14, %rax, 1), %xmm3   # xmm3 = u2[i]

	# Base of row i in A: A + i*n*8
	movq %rcx, %rax
	imulq %r12, %rax
	movq %rax, %rax2? 
	# Can't do that. Let me use another register.
	# Let me use rdx for the row base pointer.
	movq %rcx, %rdx
	imulq %r12, %rdx
	movq %rdx, %rdx
	mulq $8, %rdx           # rdx = i*n*8
	lea 0(%rsi, %rdx, 1), %rdx  # rdx = &A[i*n]

	movq $0, %r11_tmp? 
	# Need inner loop counter. Use rbx? rbx is saved. Let me use rbx.
	movq $0, %rbx           # rbx = j
	movq %rdx, %r11         # r11 = current A row pointer (but r11=w!)
	# Conflict: r11 = w. I need a separate register for A row pointer.
	# Let me use r11 for w and a different reg for A row.
	# Available regs: I have rax, rdx, rcx, rbx, rsi, and xmm regs.
	# rsi = A. Let me compute &A[i*n+j] on the fly using index.
	# Or keep a row base pointer. Let me use r11... but it's w.
	# Let me save w somewhere else. w is only needed at the end.
	# I'll reload w from stack later. For now, use r11 as A row pointer.

	# Actually, let me just use r11 as a temp for the A row base, and reload w at the end.
	movq %rdx, %r11         # r11 = &A[i*n]

.Linner_loop:
	cmpq %r12, %rbx
	jge .Lend_inner

	# j = rbx
	movq %rbx, %rax
	sall $3, %rax           # rax = j*8
	# Load A[i*n+j]
	movsd 0(%r11, %rax, 1), %xmm4    # xmm4 = A[i*n+j]

	# Load v1[j] and v2[j]
	movsd 0(%r13, %rax, 1), %xmm5    # xmm5 = v1[j]
	movsd 0(%r15, %rax, 1), %xmm6    # xmm6 = v2[j]

	# Compute u1[i]*v1[j] + u2[i]*v2[j]
	# xmm2 = u1[i], xmm3 = u2[i]
	# Need to compute u1[i]*v1[j] and u2[i]*v2[j]
	# Let me use xmm7 as temp
	movsd %xmm2, %xmm7
	mulsd %xmm5, %xmm7      # xmm7 = u1[i]*v1[j]
	movsd %xmm3, %xmm5
	mulsd %xmm6, %xmm5      # xmm5 = u2[i]*v2[j]
	addsd %xmm5, %xmm7      # xmm7 = u1[i]*v1[j] + u2[i]*v2[j]
	addsd %xmm7, %xmm4      # xmm4 = A[i*n+j] + update
	movsd %xmm4, 0(%r11, %rax, 1)  # Store back

	addq $1, %rbx
	jmp .Linner_loop

.Lend_inner:
	addq $1, %rcx
	jmp .Louter_loop

.Lafter_outer:
	# === Step 2: x = x + beta * A^T * y + z ===
	# For each i: x[i] += beta * sum_j(A[j][i] * y[j]) + z[i]
	# Since A is updated, we use the new A.
	# r8 = x, r9 = y, rax = z, rsi = A, r12 = n, xmm1 = beta

	movq $0, %rcx           # rcx = i
.Lx_loop:
	cmpq %r12, %rcx
	jge .Lx_done

	# Compute sum_j A[j][i] * y[j]
	movq $0, %rbx           # rbx = j
	pxor %xmm4, %xmm4       # xmm4 = accumulator = 0
.Lx_inner:
	cmpq %r12, %rbx
	jge .Lx_inner_done

	# A[j][i] = A[j*n + i]
	movq %rbx, %rax
	imulq %r12, %rax        # rax = j*n
	addq %rcx, %rax         # rax = j*n + i
	sall $3, %rax           # rax = (j*n+i)*8
	movsd 0(%rsi, %rax, 1), %xmm5  # xmm5 = A[j][i]
	# y[j]
	movq %rbx, %rax
	sall $3, %rax
	movsd 0(%r9, %rax, 1), %xmm6   # xmm6 = y[j]
	mulsd %xmm6, %xmm5      # xmm5 = A[j][i]*y[j]
	addsd %xmm5, %xmm4      # accumulate

	addq $1, %rbx
	jmp .Lx_inner

.Lx_inner_done:
	# xmm4 = sum_j A[j][i]*y[j]
	# x[i] += beta * xmm4 + z[i]
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%r8, %rax, 1), %xmm5  # xmm5 = x[i]
	movsd %xmm1, %xmm6
	mulsd %xmm4, %xmm6      # xmm6 = beta * sum
	addsd %xmm6, %xmm5      # x[i] + beta*sum
	# Add z[i]
	movsd 0(%rax), %xmm6    # Wait, rax = i*8, but z is in... I lost z.
	# rax was overwritten. Let me reload z[i].
	# z is at the pointer in rax? No, rax = i*8. I need the z pointer.
	# I never saved z! Let me reload from stack.
	movq 32(%rbp), %rdx     # rdx = z
	movsd 0(%rdx, %rax, 1), %xmm6  # xmm6 = z[i]
	addsd %xmm6, %xmm5      # x[i] + beta*sum + z[i]
	movsd %xmm5, 0(%r8, %rax, 1)  # Store x[i]

	addq $1, %rcx
	jmp .Lx_loop

.Lx_done:
	# === Step 3: w = w + alpha * A * x ===
	# For each i: w[i] += alpha * sum_j(A[i][j] * x[j])
	# r11 was used as temp, w is still at [rbp+8]
	# rsi = A, r8 = x (updated), r12 = n, xmm0 = alpha

	movq 8(%rbp), %r11      # r11 = w
	movq $0, %rcx           # rcx = i
.Lw_loop:
	cmpq %r12, %rcx
	jge .Lw_done

	# Row i of A
	movq %rcx, %rax
	imulq %r12, %rax
	mulq $8, %rax           # rax = i*n*8
	lea 0(%rsi, %rax, 1), %rax  # rax = &A[i*n]

	pxor %xmm4, %xmm4       # accumulator
	movq $0, %rbx           # rbx = j
.Lw_inner:
	cmpq %r12, %rbx
	jge .Lw_inner_done

	movq %rbx, %rdx
	sall $3, %rdx           # rdx = j*8
	movsd 0(%rax, %rdx, 1), %xmm5  # xmm5 = A[i][j]
	movsd 0(%r8, %rdx, 1), %xmm6   # xmm6 = x[j]
	mulsd %xmm6, %xmm5      # A[i][j]*x[j]
	addsd %xmm5, %xmm4      # accumulate

	addq $1, %rbx
	jmp .Lw_inner

.Lw_inner_done:
	# w[i] += alpha * xmm4
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%r11, %rax, 1), %xmm5  # xmm5 = w[i]
	movsd %xmm0, %xmm6
	mulsd %xmm4, %xmm6      # alpha * sum
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%r11, %rax, 1)  # Store w[i]

	addq $1, %rcx
	jmp .Lw_loop

.Lw_done:
.Ldone:
	popq %rax
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret
	.size gemver, .-gemver
