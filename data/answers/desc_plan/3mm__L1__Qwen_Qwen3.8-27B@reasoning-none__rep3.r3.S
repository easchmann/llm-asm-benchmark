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
	push %r10
	push %r9

	# After 8 pushes, rsp is offset by 64 bytes from original rsp.
	# Original args on stack (relative to current rsp):
	# [rsp+72] = A
	# [rsp+80] = B
	# [rsp+88] = F
	# [rsp+96] = C
	# [rsp+104] = D
	# [rsp+112] = G

	mov %rdi, %rbx      # ni
	mov %rsi, %r12      # nj
	mov %rdx, %r13      # nk
	mov %rcx, %r14      # nl
	mov %r8, %r15       # nm
	mov %r9, %r11       # ptrE

	mov 0x48(%rsp), %r10  # A
	mov 0x50(%rsp), %rax   # B
	mov 0x58(%rsp), %rcx   # F
	mov 0x60(%rsp), %rsi   # C
	mov 0x68(%rsp), %rdx   # D
	mov 0x70(%rsp), %rdi   # G

	# Save A, B, F, C, D, G in callee-saved or dedicated registers
	# We'll use:
	# %r10 = ptrA
	# %rax  = ptrB (temporary, reload as needed)
	# %rcx  = ptrF
	# %rsi  = ptrC
	# %rdx  = ptrD
	# %rdi  = ptrG

	# ============================================================
	# Phase 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# Loop order: i, k, j
	# ============================================================

	mov $0, %r9           # i = 0
.Lp1_i_loop:
	cmp %rbx, %r9
	jge .Lp1_done

	# Compute pointer to E row i: E + i * nj * 8
	mov %r9, %rax
	imul %r12, %rax        # rax = i * nj
	shl $3, %rax           # rax = i * nj * 8
	add %r11, %rax         # rax = ptrE_row

	# Compute pointer to A row i: A + i * nk * 8
	mov %r9, %r8
	imul %r13, %r8         # r8 = i * nk
	shl $3, %r8            # r8 = i * nk * 8
	add %r10, %r8          # r8 = ptrA_row

	# Initialize E row i to zero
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
	add %r11, %rax       # Wait, r11 is ptrE, but we need ptrB
	# Fix: ptrB was saved in %rax initially, but we've clobbered it.
	# Reload ptrB: it was in %rax at entry, but we've used it.
	# Let me re-save pointers more carefully.

	# Let me restart with a cleaner register assignment.

.Lfix:
	mov $0, %r9           # i = 0
.Lp1_i_loop2:
	cmp %rbx, %r9
	jge .Lp1_done

	# Compute pointer to E row i
	mov %r9, %rax
	imul %r12, %rax
	shl $3, %rax
	add %r11, %rax         # rax = ptrE_row

	# Compute pointer to A row i
	mov %r9, %r8
	imul %r13, %r8
	shl $3, %r8
	add %r10, %r8          # r8 = ptrA_row

	# Zero E row i
	mov %r12, %rcx
	mov %rax, %rdx
.Lp1_zero2:
	test %rcx, %rcx
	jle .Lp1_zero2_done
	movq $0, (%rdx)
	add $8, %rdx
	dec %rcx
	jne .Lp1_zero2
.Lp1_zero2_done:

	# k loop
	mov $0, %rdx           # k = 0
.Lp1_k_loop2:
	cmp %r13, %rdx
	jge .Lp1_k_done

	# Load a = A[i*nk + k]
	lea (%r8, %rdx, 8), %rsi
	movsd (%rsi), %xmm0

	# ptrB_row = ptrB + k * nj * 8
	# ptrB is at [rsp+80]
	mov %rdx, %rax
	imul %r12, %rax
	shl $3, %rax
	mov 0x50(%rsp), %r8    # r8 = ptrB
	add %rax, %r8          # r8 = ptrB_row

	# j loop: E_row[j] += a * B_row[j]
	# E_row is at %rax
	mov $0, %rsi           # j = 0
.Lp1_j_loop2:
	cmp %r12, %rsi
	jge .Lp1_j_done

	# E[rdi + j*8] += a * B[r8 + j*8]
	# rax = ptrE_row, r8 = ptrB_row
	mov %rax, %rdi
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%r8, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)

	inc %rsi
	jmp .Lp1_j_loop2
.Lp1_j_done:

	inc %rdx
	jmp .Lp1_k_loop2
.Lp1_k_done:

	inc %r9
	jmp .Lp1_i_loop2
.Lp1_done:

	# ============================================================
	# Phase 2: F = C * D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# ============================================================
	# ptrF = [rsp+88], ptrC = [rsp+96], ptrD = [rsp+104]

	mov $0, %r9           # i = 0
.Lp2_i_loop:
	cmp %r12, %r9
	jge .Lp2_done

	# ptrF_row = F + i * nl * 8
	mov %r9, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x58(%rsp), %r8    # r8 = ptrF
	add %rax, %r8          # r8 = ptrF_row

	# ptrC_row = C + i * nm * 8
	mov %r9, %rcx
	imul %r15, %rcx
	shl $3, %rcx
	mov 0x60(%rsp), %r11   # r11 = ptrC
	add %rcx, %r11         # r11 = ptrC_row

	# Zero F row i
	mov %r14, %rdi
	mov %r8, %rsi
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
	lea (%r11, %rdx, 8), %rsi
	movsd (%rsi), %xmm0

	# ptrD_row = D + k * nl * 8
	mov %rdx, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x68(%rsp), %r8    # r8 = ptrD
	add %rax, %r8          # r8 = ptrD_row

	# j loop: F_row[j] += c * D_row[j]
	# F_row is at ptrF + i*nl*8
	mov %r9, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x58(%rsp), %rdi   # rdi = ptrF
	add %rax, %rdi         # rdi = ptrF_row

	mov $0, %rsi           # j = 0
.Lp2_j_loop:
	cmp %r14, %rsi
	jge .Lp2_j_done
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%r8, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)
	inc %rsi
	jmp .Lp2_j_loop
.Lp2_j_done:

	inc %rdx
	jmp .Lp2_k_loop
.Lp2_k_done:

	inc %r9
	jmp .Lp2_i_loop
.Lp2_done:

	# ============================================================
	# Phase 3: G = E * F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# ============================================================
	# ptrE = [rsp+72], ptrF = [rsp+88], ptrG = [rsp+112]

	mov $0, %r9           # i = 0
.Lp3_i_loop:
	cmp %rbx, %r9
	jge .Lp3_done

	# ptrG_row = G + i * nl * 8
	mov %r9, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x70(%rsp), %r8    # r8 = ptrG
	add %rax, %r8          # r8 = ptrG_row

	# ptrE_row = E + i * nj * 8
	mov %r9, %rcx
	imul %r12, %rcx
	shl $3, %rcx
	mov 0x48(%rsp), %r11   # r11 = ptrE
	add %rcx, %r11         # r11 = ptrE_row

	# Zero G row i
	mov %r14, %rdi
	mov %r8, %rsi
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
	lea (%r11, %rdx, 8), %rsi
	movsd (%rsi), %xmm0

	# ptrF_row = F + k * nl * 8
	mov %rdx, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x58(%rsp), %r8    # r8 = ptrF
	add %rax, %r8          # r8 = ptrF_row

	# j loop: G_row[j] += e * F_row[j]
	# G_row is at ptrG + i*nl*8
	mov %r9, %rax
	imul %r14, %rax
	shl $3, %rax
	mov 0x70(%rsp), %rdi   # rdi = ptrG
	add %rax, %rdi         # rdi = ptrG_row

	mov $0, %rsi           # j = 0
.Lp3_j_loop:
	cmp %r14, %rsi
	jge .Lp3_j_done
	movsd (%rdi, %rsi, 8), %xmm1
	movsd (%r8, %rsi, 8), %xmm2
	mulpd %xmm0, %xmm2
	addpd %xmm2, %xmm1
	movsd %xmm1, (%rdi, %rsi, 8)
	inc %rsi
	jmp .Lp3_j_loop
.Lp3_j_done:

	inc %rdx
	jmp .Lp3_k_loop
.Lp3_k_done:

	inc %r9
	jmp .Lp3_i_loop
.Lp3_done:

.Lepilogue:
	pop %r9
	pop %r10
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size mm3, .-mm3
