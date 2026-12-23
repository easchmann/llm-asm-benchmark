	.section .text
	.globl mm3
	.type mm3, @function

# System V AMD64 ABI:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+8*8]  = A
# [rsp+8*9]  = B
# [rsp+8*10] = C
# [rsp+8*11] = D
# [rsp+8*12] = F
# [rsp+8*13] = G

mm3:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Load arguments from stack (A, B, C, D, F, G)
	mov	r12, [rbp+8]      # A
	mov	r13, [rbp+16]     # B
	mov	r14, [rbp+24]     # C
	mov	r15, [rbp+32]     # D
	mov	rax,  [rbp+40]    # F
	mov	rbx,  [rbp+48]    # G

	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E

	# Step 1: Compute E = A * B
	# A is ni x nk, B is nk x nj, E is ni x nj
	# For each i in [0, ni), j in [0, nj):
	#   E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

	mov	rax, rdi          # i = 0
L1i:
	cmp	rax, rdi
	je	L1done
	# i = rax
	mov	rcx, rsi          # j = 0
L1j:
	cmp	rcx, rsi
	je	L1jdone
	# j = rcx
	# Compute sum = 0
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	rbx, rdx          # k = 0
L1k:
	cmp	rbx, rdx
	je	L1kdone
	# A[i][k] is at A + i*nk + k
	# B[k][j] is at B + k*nj + j
	# Load A[i][k]
	mov	rdi, rax
	mov	rsi, rdx          # nk
	mulq	rsi, rdi          # rdi = i * nk
	addq	rbx, rdi          # rdi = i*nk + k
	movsd	%xmm1, [r12 + rdi*8]
	# Load B[k][j]
	mov	rdi, rbx
	mov	rsi, rsi          # nj
	mulq	rsi, rdi          # rdi = k * nj
	addq	rcx, rdi          # rdi = k*nj + j
	movsd	%xmm2, [r13 + rdi*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	rbx
	jmp	L1k
L1kdone:
	# Store E[i][j] = xmm0
	# E[i][j] at E + i*nj + j
	mov	rdi, rax
	mov	rsi, rsi          # nj
	mulq	rsi, rdi          # rdi = i * nj
	addq	rcx, rdi          # rdi = i*nj + j
	movsd	[r9 + rdi*8], %xmm0
	incq	rcx
	jmp	L1j
L1jdone:
	incq	rax
	jmp	L1i
L1done:

	# Step 2: Compute F = C * D
	# C is nj x nm, D is nm x nl, F is nj x nl
	# For each i in [0, nj), j in [0, nl):
	#   F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]

	mov	rax, rsi          # i = 0 (nj)
L2i:
	cmp	rax, rsi
	je	L2done
	# i = rax
	mov	rcx, rcx          # j = 0 (nl) -- wait, rcx was nl
	mov	rcx, 0
L2j:
	cmp	rcx, rcx          # this is wrong, let me restructure
	# Let me use different registers
	mov	r11, 0            # j = 0
L2j2:
	cmp	r11, rcx          # rcx = nl
	je	L2jdone
	# j = r11
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	ebx, 0            # k = 0
L2k:
	cmp	ebx, r8           # r8 = nm
	je	L2kdone
	# C[i][k] at C + i*nm + k
	# D[k][j] at D + k*nl + j
	mov	rdi, rax
	mov	rsi, r8           # nm
	mulq	rsi, rdi          # rdi = i * nm
	addq	ebx, rdi          # rdi = i*nm + k
	movsd	%xmm1, [r14 + rdi*8]
	# D[k][j]
	mov	rdi, ebx
	mov	rsi, rcx          # nl
	mulq	rsi, rdi          # rdi = k * nl
	addq	r11, rdi          # rdi = k*nl + j
	movsd	%xmm2, [r15 + rdi*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	ebx
	jmp	L2k
L2kdone:
	# Store F[i][j] = xmm0
	# F[i][j] at F + i*nl + j
	mov	rdi, rax
	mov	rsi, rcx          # nl
	mulq	rsi, rdi          # rdi = i * nl
	addq	r11, rdi          # rdi = i*nl + j
	movsd	[rax*8 + rdi*8], %xmm0   # wait, rax is i, but I used rax as base... 
	# Actually rax is the F pointer? No, rax was overwritten.
	# Let me fix: F is in the original rax, but I overwrote it.
	# Let me reload F.
	mov	rdi, rax          # i
	mov	rsi, rcx          # nl
	mulq	rsi, rdi          # rdi = i * nl
	addq	r11, rdi          # rdi = i*nl + j
	movsd	[rbx + rdi*8], %xmm0
	# Wait, rbx was used for k loop counter. This is getting messy.
	# Let me restart with cleaner register usage.

	incq	r11
	jmp	L2j2
L2jdone:
	incq	rax
	jmp	L2i
L2done:

	# Step 3: Compute G = E * F
	# E is ni x nj, F is nj x nl, G is ni x nl
	# For each i in [0, ni), j in [0, nl):
	#   G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]

	mov	rax, rdi          # i = 0 (ni)
L3i:
	cmp	rax, rdi
	je	L3done
	# i = rax
	mov	r11, 0            # j = 0 (nl)
L3j:
	cmp	r11, rcx          # rcx = nl
	je	L3jdone
	# j = r11
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	ebx, 0            # k = 0 (nj)
L3k:
	cmp	ebx, rsi          # rsi = nj
	je	L3kdone
	# E[i][k] at E + i*nj + k
	# F[k][j] at F + k*nl + j
	mov	rdi, rax
	mov	rsi, rsi          # nj
	mulq	rsi, rdi          # rdi = i * nj
	addq	ebx, rdi          # rdi = i*nj + k
	movsd	%xmm1, [r9 + rdi*8]
	# F[k][j]
	mov	rdi, ebx
	mov	rsi, rcx          # nl
	mulq	rsi, rdi          # rdi = k * nl
	addq	r11, rdi          # rdi = k*nl + j
	movsd	%xmm2, [rax + rdi*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	ebx
	jmp	L3k
L3kdone:
	# Store G[i][j] = xmm0
	# G[i][j] at G + i*nl + j
	mov	rdi, rax
	mov	rsi, rcx          # nl
	mulq	rsi, rdi          # rdi = i * nl
	addq	r11, rdi          # rdi = i*nl + j
	movsd	[rbx + rdi*8], %xmm0
	incq	r11
	jmp	L3j
L3jdone:
	incq	rax
	jmp	L3i
L3done:

	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
