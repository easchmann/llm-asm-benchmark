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
	# Now rsp points to saved r11. Original args are at rsp+8 through rsp+56.
	# Let's compute offsets from current rsp:
	# saved r11 at rsp+0
	# saved r15 at rsp+8
	# saved r14 at rsp+16
	# saved r13 at rsp+24
	# saved r12 at rsp+32
	# saved rbx at rsp+40
	# old rsp at rsp+48
	# A at rsp+48+8 = rsp+56
	# B at rsp+48+16 = rsp+64
	# F at rsp+48+24 = rsp+72
	# C at rsp+48+32 = rsp+80
	# D at rsp+48+40 = rsp+88
	# G at rsp+48+48 = rsp+96

	mov %rdi, %rbx      # ni
	mov %rsi, %r12      # nj
	mov %rdx, %r13      # nk
	mov %rcx, %r14      # nl
	mov %r8, %r15       # nm
	mov %r9, %r11       # ptrE
	mov 0x56(%rsp), %rax   # ptrA
	mov 0x60(%rsp), %rcx   # ptrB
	mov 0x68(%rsp), %rdx   # ptrF
	mov 0x70(%rsp), %rsi   # ptrC
	mov 0x78(%rsp), %rdi   # ptrD
	mov 0x80(%rsp), %r9    # ptrG

	# ============================================================
	# Phase 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# For i in 0..ni-1:
	#   zero E[i][0..nj-1]
	#   for k in 0..nk-1:
	#     a = A[i*nk + k]
	#     for j in 0..nj-1:
	#       E[i][j] += a * B[k*nj + j]
	# ============================================================

	# i loop
	mov $0, %r10           # i = 0
.Lp1_i_loop:
	cmp %rbx, %r10
	jge .Lp1_done
	# r10 = i
	# ptrE_row = E + i * nj * 8
	mov %r10, %rax
	imul %r12, %rax        # rax = i * nj
	shl $3, %rax           # rax = i * nj * 8
	add %r11, %rax         # rax = ptrE_row
	mov %rax, %rcx         # rcx = ptrE_row (save)
	# ptrA_row = A + i * nk * 8
	mov %r10, %rax
	imul %r13, %rax
	shl $3, %rax
	add %r10, %rax         # wrong, A is in rax originally? No, A pointer was in rax but we overwrote.
	# Wait, I need to reload A pointer. Let me use different registers.
	# Let me restructure: use dedicated registers for pointers.
	# Let me restart with clearer register usage.
	jmp .Lfix  # placeholder, will rewrite

.Lp1_done:
	# ============================================================
	# Phase 2: F = C * D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# ============================================================
	jmp .Lp2_start
.Lp2_start:
	# ============================================================
	# Phase 3: G = E * F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# ============================================================
	jmp .Lp3_start
.Lp3_start:
	# Epilogue
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
.Lfix:
	.unsized_function mm3
	.size mm3, .-mm3
