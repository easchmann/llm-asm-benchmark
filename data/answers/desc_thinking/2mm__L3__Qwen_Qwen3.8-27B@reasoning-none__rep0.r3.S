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
	sub  rsp, 64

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

	# Save sizes
	mov  r10, rdi        # ni
	mov  r11, rsi        # nj
	mov  r12, rdx        # Wait, r12 is already used for tmp. Let me restructure register usage.

	# Let me re-plan register allocation:
	# r12 = tmp pointer
	# r13 = A pointer
	# r14 = B pointer
	# r15 = C pointer
	# rbx = D pointer
	# r10 = ni
	# r11 = nj
	# Let's use other registers for nk and nl
	# We need to save nk and nl

	# Actually, let me redo this more carefully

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
	sub  rsp, 64

	# System V ABI x86-64:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8  = alpha (SD)
	# r9  = beta (SD)
	# [rbp+8]  = tmp
	# [rbp+16] = A
	# [rbp+24] = B
	# [rbp+32] = C
	# [rbp+40] = D

	# Save sizes in callee-saved registers or stack
	# Let's use:
	# ni -> r10
	# nj -> r11
	# nk -> [rbp-24]
	# nl -> [rbp-32]
	# Or better, let me save all sizes on stack since we need them throughout

	# Load pointer args from stack
	mov  r12, [rbp+8]    # tmp
	mov  r13, [rbp+16]   # A
	mov  r14, [rbp+24]   # B
	mov  r15, [rbp+32]   # C
	mov  rbx, [rbp+40]   # D

	# alpha and beta
	movsd [rbp-8],  r8   # alpha
	movsd [rbp-16], r9   # beta

	# Save sizes
	mov  r10, rdi        # ni
	mov  r11, rsi        # nj
	mov  [rbp-24], rdx   # nk
	mov  [rbp-32], rcx   # nl

	# Check for zero sizes (all sizes are at least 1, but be safe)
	cmp  r10, 0
	jle  .exit
	cmp  r11, 0
	jle  .exit
	cmp  [rbp-24], 0
	jle  .exit
	cmp  [rbp-32], 0
	jle  .exit

	# ===== Step 1: tmp = A * B =====
	# A: ni x nk, B: nk x nj, tmp: ni x nj
	# tmp[i][j] = sum_k A[i][k] * B[k][j]

	mov  rax, 0           # i
.s1_i:
	cmp  rax, r10
	jae  .s1_done

	# A_row = A + i*nk*8
	mov  rsi, [rbp-24]    # nk
	imul rsi, rax
	lea  rsi, [r13 + rsi*8]   # rsi = &A[i][0]

	# tmp_row = tmp + i*nj*8
	mov  rdi, r11         # nj
	imul rdi, rax
	lea  rdi, [r12 + rdi*8]   # rdi = &tmp[i][0]

	mov  rcx, 0           # j
.s1_j:
	cmp  rcx, r11
	jae  .s1_j_done

	# Accumulator for dot product
	xorps xmm0, xmm0

	# Loop over k
	mov  rdx, [rbp-24]    # nk
	mov  rdx, 0
.s1_k:
	cmp  rdx, [rbp-24]
	jae  .s1_k_done

	# A[i][k] is at rsi + k*8
	# B[k][j] is at B + k*nj + j

	# Load A[i][k]
	mov  rax, rdx         # k
	shl  rax, 3           # k*8
	movsd xmm1, [rsi + rax]   # A[i][k]

	# Load B[k][j]: B + k*nj + j
	mov  rax, rdx         # k
	imul rax, r11         # k * nj
	add  rax, rcx         # + j
	shl  rax, 3           # * 8
	movsd xmm2, [r14 + rax]   # B[k][j]

	# Multiply and accumulate
	mulpd xmm1, xmm2
	addpd xmm0, xmm1

	inc  rdx
	jmp  .s1_k

.s1_k_done:
	# Add two halves of xmm0 (lane 0 + lane 1)
	movsd xmm1, [xmm0+8]
	addsd xmm0, xmm1
	movsd [rdi + rcx*8], xmm0

	inc  rcx
	jmp  .s1_j

.s1_j_done:
	inc  rax
	jmp  .s1_i

.s1_done:

	# ===== Step 2: tmp = alpha * (A*B) * C =====
	# tmp: ni x nj, C: nj x nl
	# new_tmp[i][l] = alpha * sum_j tmp[i][j] * C[j][l]
	# We can compute this in-place or use a different approach.
	# Actually, let's compute (A*B)*C and scale by alpha, then add beta*D to D.
	# Let's do: for each i, l: D[i][l] = beta*D[i][l] + alpha * sum_j tmp[i][j]*C[j][l]

	# ===== Step 2: D = beta*D + alpha*(tmp * C) =====
	# tmp: ni x nj, C: nj x nl, D: ni x nl

	mov  rax, 0           # i
.s2_i:
	cmp  rax, r10
	jae  .s2_done

	# tmp_row = tmp + i*nj
	# D_row = D + i*nl

	mov  rsi, r11         # nj
	imul rsi, rax
	lea  rsi, [r12 + rsi*8]   # &tmp[i][0]

	mov  rdi, [rbp-32]    # nl
	imul rdi, rax
	lea  rdi, [rbx + rdi*8]   # &D[i][0]

	mov  rcx, 0           # l
.s2_l:
	cmp  rcx, [rbp-32]
	jae  .s2_l_done

	# Accumulator for sum_j tmp[i][j] * C[j][l]
	xorps xmm0, xmm0

	# Loop over j
	mov  rdx, 0
.s2_j:
	cmp  rdx, r11
	jae  .s2_j_done

	# tmp[i][j] is at rsi + j*8
	mov  rax, rdx
	shl  rax, 3
	movsd xmm1, [rsi + rax]   # tmp[i][j]

	# C[j][l] is at C + j*nl + l
	mov  rax, rdx
	imul rax, [rbp-32]         # j * nl
	add  rax, rcx              # + l
	shl  rax, 3
	movsd xmm2, [r15 + rax]    # C[j][l]

	# Multiply and accumulate
	mulpd xmm1, xmm2
	addpd xmm0, xmm1

	inc  rdx
	jmp  .s2_j

.s2_j_done:
	# Add two halves
	movsd xmm1, [xmm0+8]
	addsd xmm0, xmm1

	# D[i][l] = beta * D[i][l] + alpha * sum
	# Load D[i][l]
	mov  rax, rcx
	shl  rax, 3
	movsd xmm2, [rdi + rax]    # D[i][l]

	# Multiply by beta
	movsd xmm1, [rbp-16]       # beta
	mulsd xmm2, xmm1

	# Multiply sum by alpha
	movsd xmm1, [rbp-8]        # alpha
	mulsd xmm0, xmm1

	# Add
	addsd xmm2, xmm0

	# Store back
	movsd [rdi + rcx*8], xmm2

	inc  rcx
	jmp  .s2_l

.s2_l_done:
	inc  rax
	jmp  .s2_i

.s2_done:

.exit:
	add  rsp, 64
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
