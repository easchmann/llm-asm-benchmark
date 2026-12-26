	.text
	.globl mm3
	.type mm3, @function

mm3:
	# System V ABI:
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
	# [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11

	# After 6 pushes, rsp is offset by 48 bytes from original rsp.
	# Original args on stack:
	# [rsp+48+8] = A
	# [rsp+48+16] = B
	# [rsp+48+24] = F
	# [rsp+48+32] = C
	# [rsp+48+40] = D
	# [rsp+48+48] = G

	mov %rdi, %rbx      # ni
	mov %rsi, %r12      # nj
	mov %rdx, %r13      # nk
	mov %rcx, %r14      # nl
	mov %r8, %r15       # nm
	mov %r9, %r11       # ptrE
	mov 0x58(%rsp), %rax   # ptrA
	mov 0x60(%rsp), %rcx   # ptrB
	mov 0x68(%rsp), %rdx   # ptrF
	mov 0x70(%rsp), %rsi   # ptrC
	mov 0x78(%rsp), %rdi   # ptrD
	mov 0x80(%rsp), %r9    # ptrG

	# ============================================================
	# Phase 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# Loop order: i, k, j
	# ============================================================

	mov $0, %r10           # i = 0
.Lp1_i_loop:
	cmp %rbx, %r10
	jge .Lp1_done

	# Compute pointer to E row i: E + i * nj * 8
	mov %r10, %rax
	imul %r12, %rax        # rax = i * nj
	shl $3, %rax           # rax = i * nj * 8
	add %r11, %rax         # rax = ptrE_row

	# Compute pointer to A row i: A + i * nk * 8
	mov %r10, %r8
	imul %r13, %r8         # r8 = i * nk
	shl $3, %r8            # r8 = i * nk * 8
	add %r9, %r8           # r8 = ptrA_row (r9=ptrA)

	# Initialize E row i to zero
	# Zero out nj doubles starting at rax
	mov %r12, %rcx         # rcx = nj (count)
	mov %rax, %rdx         # rdx = ptrE_row
.Lp1_zero:
	test %rcx, %rcx
	jle .Lp1_zero_done
	movq $0, (%rdx)
	add $8, %rdx
	dec %rcx
	jne .Lp1_zero
.Lp1_zero_done:

	# k loop
	mov $0, %rdx           # k = 0
.Lp1_k_loop:
	cmp %r13, %rdx
	jge .Lp1_k_done

	# Load a = A[i*nk + k] = ptrA_row + k*8
	lea (%r8, %rdx, 8), %rsi   # rsi = &A[i*nk+k]
	movsd (%rsi), %xmm0          # xmm0 = a

	# ptrB_row = B + k * nj * 8
	mov %rdx, %rax
	imul %r12, %rax
	shl $3, %rax
	add %rcx, %rax          # rax = ptrB_row (rcx=ptrB)

	# j loop: E_row[j] += a * B_row[j]
	# E_row is at rax? No, ptrE_row was in rax, but we overwrote. 
	# We need to save ptrE_row. Let's use %rdi for ptrE_row.
	# But rdi was used for zero loop. Let's reload.
	mov %r10, %rax
	imul %r12, %rax
	shl $3, %rax
	add %r11, %rax         # rax = ptrE_row again
	mov %rax, %rdi         # rdi = ptrE_row

	mov $0, %rsi           # j = 0
.Lp1_j_loop:
	cmp %r12, %rsi
	jge .Lp1_j_done

	# E[rdi + j*8] += a * B[rax + j*8]
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%rax, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)

	inc %rsi
	jmp .Lp1_j_loop
.Lp1_j_done:

	inc %rdx
	jmp .Lp1_k_loop
.Lp1_k_done:

	inc %r10
	jmp .Lp1_i_loop
.Lp1_done:

	# ============================================================
	# Phase 2: F = C * D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# ============================================================
	# Reset pointers:
	# %r11 = ptrF (was ptrE, now we need ptrF)
	# Reload pointers for Phase 2
	mov 0x68(%rsp), %r11   # ptrF
	mov 0x70(%rsp), %r9    # ptrC
	mov 0x78(%rsp), %r8    # ptrD
	# %r12 = nj, %r14 = nl, %r15 = nm (callee-saved)

	mov $0, %r10           # i = 0
.Lp2_i_loop:
	cmp %r12, %r10
	jge .Lp2_done

	# ptrF_row = F + i * nl * 8
	mov %r10, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r11, %rax         # rax = ptrF_row

	# ptrC_row = C + i * nm * 8
	mov %r10, %rcx
	imul %r15, %rcx
	shl $3, %rcx
	add %r9, %rcx          # rcx = ptrC_row

	# Zero F row i
	mov %r14, %rdi
	mov %rax, %rsi
.Lp2_zero:
	test %rdi, %rdi
	jle .Lp2_zero_done
	movq $0, (%rsi)
	add $8, %rsi
	dec %rdi
	jne .Lp2_zero
.Lp2_zero_done:

	# k loop
	mov $0, %rdx           # k = 0
.Lp2_k_loop:
	cmp %r15, %rdx
	jge .Lp2_k_done

	# c = C[i*nm + k]
	lea (%rcx, %rdx, 8), %rsi
	movsd (%rsi), %xmm0

	# ptrD_row = D + k * nl * 8
	mov %rdx, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r8, %rax          # rax = ptrD_row

	# j loop
	mov %r10, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r11, %rax         # rax = ptrF_row
	mov %rax, %rdi         # rdi = ptrF_row

	mov $0, %rsi           # j = 0
.Lp2_j_loop:
	cmp %r14, %rsi
	jge .Lp2_j_done
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%rax, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)
	inc %rsi
	jmp .Lp2_j_loop
.Lp2_j_done:

	inc %rdx
	jmp .Lp2_k_loop
.Lp2_k_done:

	inc %r10
	jmp .Lp2_i_loop
.Lp2_done:

	# ============================================================
	# Phase 3: G = E * F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# ============================================================
	# Pointers:
	# %r11 = ptrE (reload)
	# %r9 = ptrF (reload)
	# %r8 = ptrG (reload)
	mov 0x50(%rsp), %r11   # ptrE
	mov 0x68(%rsp), %r9    # ptrF
	mov 0x80(%rsp), %r8    # ptrG

	mov $0, %r10           # i = 0
.Lp3_i_loop:
	cmp %rbx, %r10
	jge .Lp3_done

	# ptrG_row = G + i * nl * 8
	mov %r10, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r8, %rax          # rax = ptrG_row

	# ptrE_row = E + i * nj * 8
	mov %r10, %rcx
	imul %r12, %rcx
	shl $3, %rcx
	add %r11, %rcx         # rcx = ptrE_row

	# Zero G row i
	mov %r14, %rdi
	mov %rax, %rsi
.Lp3_zero:
	test %rdi, %rdi
	jle .Lp3_zero_done
	movq $0, (%rsi)
	add $8, %rsi
	dec %rdi
	jne .Lp3_zero
.Lp3_zero_done:

	# k loop
	mov $0, %rdx           # k = 0
.Lp3_k_loop:
	cmp %r12, %rdx
	jge .Lp3_k_done

	# e = E[i*nj + k]
	lea (%rcx, %rdx, 8), %rsi
	movsd (%rsi), %xmm0

	# ptrF_row = F + k * nl * 8
	mov %rdx, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r9, %rax          # rax = ptrF_row

	# j loop
	mov %r10, %rax
	imul %r14, %rax
	shl $3, %rax
	add %r8, %rax          # rax = ptrG_row
	mov %rax, %rdi         # rdi = ptrG_row

	mov $0, %rsi           # j = 0
.Lp3_j_loop:
	cmp %r14, %rsi
	jge .Lp3_j_done
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%rax, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)
	inc %rsi
	jmp .Lp3_j_loop
.Lp3_j_done:

	inc %rdx
	jmp .Lp3_k_loop
.Lp3_k_done:

	inc %r10
	jmp .Lp3_i_loop
.Lp3_done:

.Lepilogue:
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size mm3, .-mm3
