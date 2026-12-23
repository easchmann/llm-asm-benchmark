	.text
	.globl mm2
	.type mm2, @function

mm2:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	movaps [rsp+48], xmm6
	movaps [rsp+40], xmm7

	# Save original rsp
	mov rbp, rsp
	# rbp is now pointing to saved rbx etc.
	# Arguments are at:
	# rbp+8: saved r15
	# rbp+16: saved r14
	# rbp+24: saved r13
	# rbp+32: saved r12
	# rbp+40: saved rbx  (wait, I pushed rbx after rbp)
	# Actually:
	# After push rbp, push rbx, push r12, push r13, push r14, push r15:
	# rsp+0: r15
	# rsp+8: r14
	# rsp+16: r13
	# rsp+24: r12
	# rsp+32: rbx
	# rsp+40: rbp (saved)
	# rsp+48: return address
	# rsp+56: alpha
	# rsp+64: beta
	# rsp+72: tmp
	# rsp+80: A
	# rsp+88: B
	# rsp+96: C
	# rsp+104: D

	# I saved xmm6 and xmm7 at [rsp+48] and [rsp+40] but that overwrites saved rbp and return addr!
	# Let me fix this.

	# Let me redo with a proper stack frame.

	# Restart:
	# Actually, I already pushed. Let me just use a cleaner approach.

	# Let me unwind and restart the function properly.

	# I'll write a clean version:

	# Clean version below, replacing the whole function
	jmp mm2_real  # placeholder

	.size mm2, .-mm2

	.text
	.globl mm2_real
	.type mm2_real, @function
mm2_real:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 16
	movaps [rsp+8], xmm6
	movaps [rsp+0], xmm7

	mov rbp, rsp

	# Load arguments
	mov rax, [rbp+8]      # ni
	mov rbx, [rbp+16]     # nj
	mov r12, [rbp+24]     # nk
	mov r13, [rbp+32]     # nl
	movapd xmm0, [rbp+40] # alpha
	movapd xmm1, [rbp+48] # beta
	mov r14, [rbp+56]     # tmp
	mov r15, [rbp+64]     # A
	mov rsi, [rbp+72]     # B
	mov rdi, [rbp+80]     # C
	mov rdx, [rbp+88]     # D

	# rax = ni, rbx = nj, r12 = nk, r13 = nl
	# r14 = tmp, r15 = A, rsi = B, rdi = C, rdx = D
	# xmm0 = alpha, xmm1 = beta

	# Step 1: tmp = alpha * (A * B)
	mov r8, rax      # r8 = ni
	mov r9, 0        # i

L_i_loop:
	cmp r9, r8
	jge L_step1_done

	# For row i of A and tmp
	mov r10, r9
	imul r10, r12     # r10 = i * nk
	lea r11, [r15+r10]  # r11 = &A[i][0]

	mov r10, r9
	imul r10, rbx     # r10 = i * nj
	lea r11, [r14+r10]  # r11 = &tmp[i][0]

	mov r10, 0       # j = 0
L_j_loop:
	cmp r10, rbx
	jge L_next_i

	# Compute dot product A[i][0..nk-1] . B[0..nk-1][j]
	mov r12r, 0      # k = 0
	movq xmm2, 0     # sum = 0

L_k_loop:
	cmp r12r, r12
	jge L_k_done

	# A[i][k] at r15 + i*nk + k
	mov r13r, r9
	imul r13r, r12
	add r13r, r12r
	lea r13r, [r15+r13r]
	movsd xmm3, [r13r]

	# B[k][j] at rsi + k*nj + j
	mov r13r, r12r
	imul r13r, rbx
	add r13r, r10
	lea r13r, [rsi+r13r]
	movsd xmm4, [r13r]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r12r
	jmp L_k_loop

L_k_done:
	mulsd xmm2, xmm0

	# Store tmp[i][j]
	mov r13r, r9
	imul r13r, rbx
	add r13r, r10
	lea r13r, [r14+r13r]
	movsd [r13r], xmm2

	inc r10
	jmp L_j_loop

L_next_i:
	inc r9
	jmp L_i_loop

L_step1_done:
	# Step 2: D = beta * D + tmp * C
	# For each i in [0, ni), j in [0, nl):
	#   sum = 0
	#   for l in [0, nj):
	#     sum += tmp[i][l] * C[l][j]
	#   D[i][j] = beta * D[i][j] + sum

	mov r8, rax      # r8 = ni
	mov r9, 0        # i

L_i_loop2:
	cmp r9, r8
	jge L_step2_done

	mov r10, 0       # j = 0
L_j_loop2:
	cmp r10, r13
	jge L_next_i2

	movq xmm2, 0     # sum = 0
	mov r11, 0       # l = 0

L_l_loop:
	cmp r11, rbx
	jge L_l_done

	# tmp[i][l] at r14 + i*nj + l
	mov r12r2, r9
	imul r12r2, rbx
	add r12r2, r11
	lea r12r2, [r14+r12r2]
	movsd xmm3, [r12r2]

	# C[l][j] at rdi + l*nl + j
	mov r12r2, r11
	imul r12r2, r13
	add r12r2, r10
	lea r12r2, [rdi+r12r2]
	movsd xmm4, [r12r2]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r11
	jmp L_l_loop

L_l_done:
	# D[i][j] = beta * D[i][j] + sum
	# D[i][j] at rdx + i*nl + j
	mov r12r2, r9
	imul r12r2, r13
	add r12r2, r10
	lea r12r2, [rdx+r12r2]
	movsd xmm5, [r12r2]
	mulsd xmm5, xmm1
	addsd xmm2, xmm5
	movsd [r12r2], xmm2

	inc r10
	jmp L_j_loop2

L_next_i2:
	inc r9
	jmp L_i_loop2

L_step2_done:
	# Restore
	movapd xmm7, [rsp+0]
	movapd xmm6, [rsp+8]
	leave
	ret

	.size mm2_real, .-mm2_real
