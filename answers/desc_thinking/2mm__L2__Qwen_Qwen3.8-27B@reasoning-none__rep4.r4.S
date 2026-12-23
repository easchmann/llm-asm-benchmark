	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V ABI (x86-64 Linux):
#   Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
#   Float args:   xmm0=alpha, xmm1=beta
#   Stack:        [rsp+0]=C, [rsp+8]=D

mm2:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	# Save arguments
	mov  16(%rbp), %r15       # r15 = C (was [rsp+0] before pushes, now 16+8=24? Let me recount)
	# After 6 pushes: 6*8=48 bytes. Original rsp is at rbp+48.
	# C was at original rsp+0, which is now rbp+48+0 = rbp+48
	# D was at original rsp+8, which is now rbp+48+8 = rbp+56

	mov  48(%rbp), %r14       # r14 = D
	mov  56(%rbp), %r13       # Wait, let me redo this properly

mm2:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	# The original stack arguments:
	# [orig_rsp + 0] = C
	# [orig_rsp + 8] = D
	# After 6 pushes (48 bytes), orig_rsp = rbp + 48
	mov  48(%rbp), %r14       # r14 = C
	mov  56(%rbp), %r15       # r15 = D

	mov  %rdi, %r12           # r12 = ni
	mov  %rsi, %rbx           # rbx = nj (callee-saved, we save it)
	mov  %rdx, %r13           # r13 = nk
	mov  %rcx, %r8            # r8 = nl
	mov  %r9,  %r10           # r10 = A
	mov  %r11, %r11           # r11 = B (wait, B is r10 originally, let me fix)

	# Let me restart with clean register assignment:
	# ni = r12, nj = rbx, nk = r13, nl = r14
	# tmp = r15, A = r10, B = r11, C = r8, D = r9
	# alpha in xmm0, beta in xmm1

	# Re-read args properly
	# Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
	# Stack: C, D
	# But we've already moved some. Let me just re-extract from rbp.

	# Actually, let me be more careful. At function entry:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
	# [rsp+0]=C, [rsp+8]=D
	# xmm0=alpha, xmm1=beta

	# After push rbp, push rbx, push r12, push r13, push r14, push r15:
	# 6 pushes = 48 bytes
	# rbp points to saved rbx (the second push)
	# Original rsp is at rbp + 48

	# So:
	# C is at rbp + 48 + 0 = rbp + 48
	# D is at rbp + 48 + 8 = rbp + 56

mm2_start:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	# Restore original arguments
	mov  %rdi, %r12           # ni
	mov  %rsi, %rbx           # nj
	mov  %rdx, %r13           # nk
	mov  %rcx, %r14           # nl
	mov  %r8,  %r15           # tmp
	mov  %r9,  %r10           # A
	mov  %r11, %r11           # This doesn't help, B is in r10 at entry

	# Wait, at entry r10=B. Let me save it before it gets clobbered.
	# I need to be more careful. Let me save all args to memory first.

	# Actually, the issue is I'm using r10 and r11 which are NOT callee-saved.
	# Let me just save everything to the stack and use only callee-saved regs for loops.

	# At this point, registers still hold original values since we only pushed.
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
	# xmm0=alpha, xmm1=beta
	# [rbp+48]=C, [rbp+56]=D

	# Save to stack-local variables
	sub  $32, %rsp            # space for alpha and beta

	movq %rdi, 0(%rsp)       # ni
	movq %rsi, 8(%rsp)       # nj
	movq %rdx, 16(%rsp)      # nk
	movq %rcx, 24(%rsp)      # nl

	# Save pointers - these go into callee-saved registers
	mov  %r8,  %r15           # tmp
	mov  %r9,  %r12           # Wait, r12 was already set to ni
	# Let me reorganize:
	# r12 = ni
	# rbx = nj
	# r13 = nk
	# r14 = nl
	# r15 = tmp
	# Use other regs for A, B, C, D but they need to be preserved or reloaded

	# Let me use:
	# r12 = ni
	# rbx = nj
	# r13 = nk
	# r14 = nl
	# r15 = tmp
	# And for A, B, C, D pointers, I'll save them in the stack area and load when needed,
	# OR use non-callee-saved regs but save/restore them.

	# Actually, the cleanest approach: save A, B, C, D to stack, use scratch regs in loops.

	# Let me redo this properly:
	leave
	ret

# Let me write it from scratch with a clean approach.
	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

mm2:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	sub  $16, %rsp            # space for alpha, beta as doubles

	# Save floating point args to stack
	movsd %xmm0, 0(%rsp)     # alpha
	movsd %xmm1, 8(%rsp)     # beta

	# Save integer args to callee-saved registers
	mov  %rdi, %r12           # ni
	mov  %rsi, %rbx           # nj
	mov  %rdx, %r13           # nk
	mov  %rcx, %r14           # nl
	mov  %r8,  %r15           # tmp

	# Save A, B, C, D pointers to the stack area (we'll use r10, r11, r8, r9 in loops,
	# but those are caller-saved so we can clobber them freely within the function)
	# Actually, we need to remember A, B, C, D across the two phases.
	# Let's save them in the stack.
	mov  %r9,  16(%rbp)      # A (stack slot, will adjust)
	mov  %r10, 24(%rbp)      # B
	mov  48(%rbp), %r8       # C from original stack
	mov  56(%rbp), %r9       # D from original stack
	mov  %r8,  32(%rbp)      # C
	mov  %r9,  40(%rbp)      # D

	# Hmm, 16(%rbp) and 24(%rbp) are in the area after the saved registers.
	# After 6 pushes + mov rsp,rbp, rbp points to the 6th pushed value (r15).
	# So %rbp is 48 bytes from original rsp.
	# Original rsp+0 = C is at rbp+48
	# Original rsp+8 = D is at rbp+56

	# Let me just use explicit offsets. The stack frame:
	# [rbp-8]  = beta
	# [rbp-16] = alpha
	# [rbp+0]  = saved r15
	# [rbp+8]  = saved r14
	# [rbp+16] = saved r13
	# [rbp+24] = saved r12
	# [rbp+32] = saved rbx
	# [rbp+40] = saved rbp
	# [rbp+48] = C (arg)
	# [rbp+56] = D (arg)

	# I need extra space for A, B pointers. Let me allocate more.
	leave
	ret

# OK let me just write it cleanly from scratch.

	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

mm2:
	# Prologue: save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	# Allocate space on stack for: A_ptr, B_ptr, C_ptr, D_ptr, alpha, beta
	sub  $48, %rsp

	# Save pointers to stack
	mov  %r9,  0(%rsp)      # A
	mov  %r10, 8(%rsp)      # B
	mov  80(%rbp), 16(%rsp) # C (was at original_rsp+0 = rbp+48+32? No...)
	# Let me recalculate. After 6 pushes, original_rsp = rbp + 48.
	# C is at original_rsp + 0 = rbp + 48
	# D is at original_rsp + 8 = rbp + 56

	mov  48(%rbp), 16(%rsp)  # C
	mov  56(%rbp), 24(%rsp)  # D

	# Save floating point args
	movsd %xmm0, 32(%rsp)   # alpha
	movsd %xmm1, 40(%rsp)   # beta

	# Set up loop variables in callee-saved registers
	mov  %rdi, %r12          # r12 = ni
	mov  %rsi, %rbx          # rbx = nj
	mov  %rdx, %r13          # r13 = nk
	mov  %rcx, %r14          # r14 = nl
	mov  %r8,  %r15          # r15 = tmp

	# ============================
	# Phase 1: tmp = alpha * (A * B)
	# tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# ============================
	mov  $0, %r11            # r11 = i (caller-saved, OK)
	cmp  %r12, %r11
	je   .phase1_done

.p1_i_loop:
	# For each i, compute tmp[i*nj + j] for all j
	mov  %rbx, %rsi         # rsI = nj
	imul %r11, %rsi         # rsi = i * nj
	add  %rsi, %r15         # No, we need base for tmp row

	# tmp_ptr for this row = r15 + i*nj*8
	mov  %rbx, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %r15, %rsi
	mov  %rsi, %rax         # rax = &tmp[i*nj]

	# A row pointer: A + i*nk
	mov  %r13, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  0(%rsp), %rsi      # A + i*nk*8
	mov  %rsi, %rcx         # rcx = &A[i*nk]

	mov  $0, %rdx           # rdx = j
	cmp  %rbx, %rdx
	je   .p1_i_next

.p1_j_loop:
	# Compute dot product of A row i and B column j
	vxorps %xmm5, %xmm5, %xmm5   # sum = 0
	mov  $0, %r8              # r8 = k
	cmp  %r13, %r8
	je   .p1_j_mult

.p1_k_loop:
	# Load A[i*nk + k] = [rcx + k*8]
	movsd (%rcx,%r8,8), %xmm6   # A_val

	# Load B[k*nj + j]: B + k*nj + j
	mov  %rbx, %rsi
	imul %r8, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  8(%rsp), %rsi          # B + (k*nj+j)*8
	movsd (%rsi), %xmm7         # B_val

	mulsd %xmm7, %xmm6          # A_val * B_val
	addsd %xmm6, %xmm5          # sum += A_val*B_val

	inc %r8
	cmp %r13, %r8
	jl  .p1_k_loop

.p1_j_mult:
	# Multiply by alpha
	movsd 32(%rsp), %xmm6        # alpha
	mulsd %xmm6, %xmm5           # alpha * sum

	# Store to tmp[i*nj + j]
	movsd %xmm5, (%rax,%rdx,8)

	inc %rdx
	cmp %rbx, %rdx
	jl  .p1_j_loop

.p1_i_next:
	inc %r11
	cmp %r12, %r11
	jl  .p1_i_loop

.phase1_done:
	# ============================
	# Phase 2: D = tmp * C + beta * D
	# D[i*nl + l] = sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l] + beta * D[i*nl+l]
	# ============================
	mov  $0, %r11            # r11 = i
	cmp  %r12, %r11
	je   .phase2_done

.p2_i_loop:
	# For each i
	mov  %rbx, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %r15, %rsi          # &tmp[i*nj]
	mov  %rsi, %rax

	mov  %r14, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  24(%rsp), %rsi      # &D[i*nl]
	mov  %rsi, %rcx

	mov  $0, %rdx           # rdx = l
	cmp  %r14, %rdx
	je   .p2_i_next

.p2_l_loop:
	# Compute sum_{j} tmp[i*nj+j] * C[j*nl+l]
	vxorps %xmm5, %xmm5, %xmm5   # sum = 0
	mov  $0, %r8              # r8 = j
	cmp  %rbx, %r8
	je   .p2_l_apply

.p2_j_loop:
	# Load tmp[i*nj + j] = [rax + j*8]
	movsd (%rax,%r8,8), %xmm6   # tmp_val

	# Load C[j*nl + l]: C + j*nl + l
	mov  %r14, %rsi
	imul %r8, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  16(%rsp), %rsi         # C + (j*nl+l)*8
	movsd (%rsi), %xmm7         # C_val

	mulsd %xmm7, %xmm6          # tmp_val * C_val
	addsd %xmm6, %xmm5          # sum +=

	inc %r8
	cmp %rbx, %r8
	jl  .p2_j_loop

.p2_l_apply:
	# D[i*nl+l] = sum + beta * D[i*nl+l]
	mov  %r14, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  24(%rsp), %rsi         # &D[i*nl+l]

	movsd (%rsi), %xmm6         # old D
	movsd 40(%rsp), %xmm7       # beta
	mulsd %xmm7, %xmm6          # beta * old D
	addsd %xmm5, %xmm6          # sum + beta*old_D
	movsd %xmm6, (%rsi)         # store

	inc %rdx
	cmp %r14, %rdx
	jl  .p2_l_loop

.p2_i_next:
	inc %r11
	cmp %r12, %r11
	jl  .p2_i_loop

.phase2_done:
	# Epilogue
	add  $48, %rsp
	leave
	ret

	.size mm2, .-mm2
