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
	sub  rsp, 32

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
	# tmp[i][j] = sum_k A[i][k] * B[k][j]

	mov  rax, 0           # i
.s1_i:
	cmp  rax, r10
	jae  .s1_done

	# A_row = A + i*nk*8
	mov  rsi, rdx
	imul rsi, rax
	lea  rsi, [r13 + rsi*8]   # rsi = &A[i][0]

	# tmp_row = tmp + i*nj*8
	mov  rdi, r11
	imul rdi, rax
	lea  rdi, [r12 + rdi*8]   # rdi = &tmp[i][0]

	mov  rcx, 0           # j
.s1_j:
	cmp  rcx, r11
	jae  .s1_j_done

	# Accumulator for dot product
	xorps xmm0, xmm0

	# Loop over k
	mov  rdx, 0
.s1_k:
	cmp  rdx, r10  # BUG: r10 is ni, not nk. We need nk.

	# We lost nk in rdx. Let's reload it.
	# Actually, we need to save nk somewhere. Let me restructure.

.exit:
	add  rsp, 32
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
