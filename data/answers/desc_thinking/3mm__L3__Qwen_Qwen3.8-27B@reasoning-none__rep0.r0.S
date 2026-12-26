	.text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D,
#           double *G)
#
# Entry:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
#
# Strategy: three scalar matrix multiplies using nested loops.
# Use SSE2 for double arithmetic.

mm3:
	push rbp
	mov rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r10
	push r11
	sub rsp, 8    # extra padding for alignment

	# After 7 pushes + sub 8: rsp = rbp - 56 - 8 = rbp - 64. 
	# 64 % 16 = 0. Good.
	# Original rsp at entry was 8 mod 16. After push rbp: 0 mod 16.
	# After 7 more pushes: 56, so 56 mod 16 = 8. After sub 8: 64 mod 16 = 0. 

	# Save sizes and pointers to stack/registers:
	# [rbp-8]  = G
	# [rbp-16] = ni
	# [rbp-24] = nj
	# [rbp-32] = nk
	# [rbp-40] = nl
	# [rbp-48] = nm
	# [rbp-56] = A
	# [rbp-64] = B   -- wait, that conflicts with rsp. Let me check.
	# rsp = rbp - 64. So [rbp-64] is at rsp, which is valid (it's the current top).
	# But [rbp-64] and beyond would be below rsp. I only need up to [rbp-56] for B.
	# Let me recount: I need G, ni, nj, nk, nl, nm, A, B, C, D, E, F = 12 values = 96 bytes.
	# But I have r9=E, rbx=A, r12=B, r13=F, r14=C, r15=D in registers.
	# So I only need to store: G, ni, nj, nk, nl, nm = 6 values = 48 bytes.
	# [rbp-8] through [rbp-56]. That's fine, rsp is at rbp-64.
	
	mov [rbp-8],  [rbp+48]   # G
	mov [rbp-16], rdi        # ni
	mov [rbp-24], rsi        # nj
	mov [rbp-32], rdx        # nk
	mov [rbp-40], rcx        # nl
	mov [rbp-48], r8         # nm
	mov rbx,  [rbp+8]        # A
	mov r12,  [rbp+16]       # B
	mov r13,  [rbp+24]       # F
	mov r14,  [rbp+32]       # C
	mov r15,  [rbp+40]       # D
	# E is in r9

	# ============ STEP 1: E = A * B ============
	# E(i,j) = sum_k A(i,k) * B(k,j)
	# A(i,k) = A + (i*nk + k)*8
	# B(k,j) = B + (k*nj + j)*8
	# E(i,j) = E + (i*nj + j)*8
	
	mov r10, rdi        # i = 0
.step1_i_test:
	cmp r10, rdi
	je .step1_done
	mov r11, rsi        # j = 0
.step1_j_test:
	cmp r11, rsi
	je .step1_i_next
	vxorps xmm0, xmm0   # acc = 0
	mov rax, rdx        # k = 0
.step1_k_test:
	cmp rax, rdx
	je .step1_store
	# Compute A(i,k) address: i*nk + k
	mov rdx, r10
	imul rdx, rdx       # rdx = i * nk (rdx was nk, now rdx = i*nk, but we lost nk!)
	# Problem: I need nk for this. Let me reload from [rbp-32].
	
	# OK I clearly need to be more careful. Let me use [rbp-32] for nk etc.
	
	# A(i,k) index = i * nk + k
	mov rdx, r10
	imul rdx, [rbp-32]  # rdx = i * nk
	add rdx, rax        # rdx = i*nk + k
	# But wait, rax is k, and I'm about to use rdx for the index. But rdx was nk originally.
	# I'm using rdx as a temp. That's fine since I reload nk from [rbp-32] each time.
	vmovsd xmm1, [rbx + rdx*8]
	
	# B(k,j) index = k * nj + j
	mov rdx, rax        # rdx = k
	imul rdx, [rbp-24]  # rdx = k * nj (nj = [rbp-24])
	add rdx, r11        # rdx = k*nj + j
	vmulsd xmm1, [r12 + rdx*8]
	vaddsd xmm0, xmm1
	
	inc rax
	jmp .step1_k_test
.step1_store:
	# E(i,j) index = i * nj + j
	mov rdx, r10
	imul rdx, [rbp-24]  # rdx = i * nj
	add rdx, r11        # rdx = i*nj + j
	vmovsd [r9 + rdx*8], xmm0
	inc r11
	jmp .step1_j_test
.step1_i_next:
	inc r10
	jmp .step1_i_test
.step1_done:

	# ============ STEP 2: F = C * D ============
	# F(i,j) = sum_k C(i,k) * D(k,j)
	# C(i,k) = C + (i*nm + k)*8
	# D(k,j) = D + (k*nl + j)*8
	# F(i,j) = F + (i*nl + j)*8
	
	mov r10, rsi        # i = 0, outer goes to nj
.step2_i_test:
	cmp r10, rsi
	je .step2_done
	mov r11, rcx        # j = 0, middle goes to nl
.step2_j_test:
	cmp r11, rcx
	je .step2_i_next
	vxorps xmm0, xmm0
	mov rax, r8         # k = 0, inner goes to nm
.step2_k_test:
	cmp rax, r8
	je .step2_store
	# C(i,k) index = i * nm + k
	mov rdx, r10
	imul rdx, [rbp-48]  # rdx = i * nm
	add rdx, rax        # rdx = i*nm + k
	vmovsd xmm1, [r14 + rdx*8]
	
	# D(k,j) index = k * nl + j
	mov rdx, rax
	imul rdx, [rbp-40]  # rdx = k * nl
	add rdx, r11        # rdx = k*nl + j
	vmulsd xmm1, [r15 + rdx*8]
	vaddsd xmm0, xmm1
	
	inc rax
	jmp .step2_k_test
.step2_store:
	# F(i,j) index = i * nl + j
	mov rdx, r10
	imul rdx, [rbp-40]  # rdx = i * nl
	add rdx, r11        # rdx = i*nl + j
	vmovsd [r13 + rdx*8], xmm0
	inc r11
	jmp .step2_j_test
.step2_i_next:
	inc r10
	jmp .step2_i_test
.step2_done:

	# ============ STEP 3: G = E * F ============
	# G(i,j) = sum_k E(i,k) * F(k,j)
	# E(i,k) = E + (i*nj + k)*8
	# F(k,j) = F + (k*nl + j)*8
	# G(i,j) = G + (i*nl + j)*8
	
	mov r10, rdi        # i = 0, outer goes to ni
.step3_i_test:
	cmp r10, rdi
	je .step3_done
	mov r11, rcx        # j = 0, middle goes to nl
.step3_j_test:
	cmp r11, rcx
	je .step3_i_next
	vxorps xmm0, xmm0
	mov rax, rsi        # k = 0, inner goes to nj
.step3_k_test:
	cmp rax, rsi
	je .step3_store
	# E(i,k) index = i * nj + k
	mov rdx, r10
	imul rdx, [rbp-24]  # rdx = i * nj
	add rdx, rax        # rdx = i*nj + k
	vmovsd xmm1, [r9 + rdx*8]
	
	# F(k,j) index = k * nl + j
	mov rdx, rax
	imul rdx, [rbp-40]  # rdx = k * nl
	add rdx, r11        # rdx = k*nl + j
	vmulsd xmm1, [r13 + rdx*8]
	vaddsd xmm0, xmm1
	
	inc rax
	jmp .step3_k_test
.step3_store:
	# G(i,j) index = i * nl + j
	mov rdx, r10
	imul rdx, [rbp-40]  # rdx = i * nl
	add rdx, r11        # rdx = i*nl + j
	vmovsd [rdx*8 + [rbp-8]], xmm0
	inc r11
	jmp .step3_j_test
.step3_i_next:
	inc r10
	jmp .step3_i_test
.step3_done:

	# Epilogue
	add rsp, 8
	pop r11
	pop r10
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret

	.size mm3, .-mm3
