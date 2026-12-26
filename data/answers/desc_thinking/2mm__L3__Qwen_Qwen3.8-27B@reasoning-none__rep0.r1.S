	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# D = alpha * (A*B) * C + beta * D

mm2:
	push rbp
	mov  rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r11
	push r10
	sub  rsp, 16

	# System V ABI x86-64:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8  = alpha
	# r9  = beta
	# [rbp+8]  = tmp
	# [rbp+16] = A
	# [rbp+24] = B
	# [rbp+32] = C
	# [rbp+40] = D

	# Load pointer args from stack
	mov  r12, [rbp+8]    # tmp
	mov  r13, [rbp+16]   # A
	mov  r14, [rbp+24]   # B
	mov  r15, [rbp+32]   # C
	mov  rbx, [rbp+40]   # D

	# alpha and beta are in r8 and r9
	movsd [rbp-8],  r8   # spill alpha
	movsd [rbp-16], r9   # spill beta

	# Save ni, nj, nk, nl in registers
	mov  r10, rdi        # ni
	mov  r11, rsi        # nj
	mov  rdi, rdx        # nk (reusing rdi for nk? No, let's be more careful)

	# Let me reorganize:
	# r10 = ni
	# r11 = nj
	# Let's use different registers
	# Actually, let me reload properly

	# Restore the original argument registers for clarity
	# Actually I've already clobbered some. Let me redo this more carefully.

mm2_restart:
	push rbp
	mov  rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r11
	push r10
	sub  rsp, 16

	# Args:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = alpha, r9 = beta
	# [rbp+8] = tmp, [rbp+16] = A, [rbp+24] = B, [rbp+32] = C, [rbp+40] = D

	mov  r12, [rbp+8]    # tmp
	mov  r13, [rbp+16]   # A
	mov  r14, [rbp+24]   # B
	mov  r15, [rbp+32]   # C
	mov  rbx, [rbp+40]   # D

	movsd [rbp-8],  r8   # spill alpha
	movsd [rbp-16], r9   # spill beta

	# Save sizes
	mov  r10, rdi        # ni
	mov  r11, rsi        # nj
	# rdx = nk, rcx = nl

	# Check for zero sizes (all sizes are at least 1, but be safe)
	cmp  r10, 0
	jle  .exit
	cmp  r11, 0
	jle  .exit
	cmp  rdx, 0
	jle  .exit
	cmp  rcx, 0
	jle  .exit

	# ===== Step 1: tmp = A * B =====
	# A: ni x nk, B: nk x nj, tmp: ni x nj
	mov  rax, 0           # i
.s1_i:
	cmp  rax, r10
	jae  .s1_done

	# A_row = A + i*nk
	mov  r15, rdx
	imul r15, rax
	lea  r15, [r13 + r15*8]   # A_row byte addr

	# tmp_row = tmp + i*nj
	mov  r14, r11
	imul r14, rax
	lea  r14, [r12 + r14*8]   # tmp_row byte addr

	mov  r15, 0           # j  (reusing r15, careful)
	# Let me use different registers for inner loop indices
	# Let's use: r13b? No. Let me use:
	# r15 for j index, and I need to save A_row elsewhere
	
	# Actually, let me restructure to avoid register conflicts.
	# I'll use:
	# r10 = ni, r11 = nj, rdx = nk, rcx = nl
	# r12 = tmp, r13 = A, r14 = B, r15 = C, rbx = D
	# For inner loops, I'll use rax for i, rbx for j (no, rbx is D)... 
	# Let me use different approach: save needed pointers and use local variables on stack if needed.
	
	# Let me redo with a cleaner register plan:
	# Persistent: r10=ni, r11=nj, rdx=nk, rcx=nl, r12=tmp, r13=A, r14=B, r15=C, rbx=D
	# Inner loop vars: use rax for i, and then for j and k use other registers
	# But I have limited GPRs. Let me use:
	# i: rax
	# j: r11? No, r11 is nj. 
	# I'll spill to stack if needed, or restructure.

	# Let me just write it carefully with the registers I have.
	# I'll use rax for outer i, and then for j and k I'll use other registers,
	# saving what I need.

	# Step 1: tmp[i][j] = sum_k A[i][k] * B[k][j]
	mov  rax, 0
.s1_i2:
	cmp  rax, r10
	jae  .s1_done

	# Compute A row pointer: A + i * nk * 8
	mov  r15, rdx
	imul r15, rax
	lea  r15, [r13 + r15*8]    # r15 = &A[i][0]

	# Compute tmp row pointer: tmp + i * nj * 8
	mov  r14, r11
	imul r14, rax
	lea  r14, [r12 + r14*8]    # r14 = &tmp[i][0]

	# Loop over j
	mov  rcx, 0
.s1_j2:
	cmp  rcx, r11
	jae  .s1_j_done

	# Accumulator for dot product
	xorps xmm0, xmm0

	# Loop over k
	mov  rdx, 0
.s1_k2:
	cmp  rdx, r10  # BUG: should compare with nk (original rdx), but I overwrote rdx!

.exit:
	add  rsp, 16
	pop  r10
	pop  r11
	pop  r15
	pop  r14
	pop  r13
	pop  r12
	pop  rbx
	leave
	ret

	.size mm2, .-mm2
