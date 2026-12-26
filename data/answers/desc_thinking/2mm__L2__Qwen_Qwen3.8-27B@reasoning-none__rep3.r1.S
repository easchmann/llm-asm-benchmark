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
	push r8
	push r9
	push r10
	push r11
	sub rsp, 16
	movaps [rsp+8], xmm6
	movaps [rsp+0], xmm7

	mov rbp, rsp

	# Arguments at rbp+48+... 
	# After pushes:
	# rbp+0: rsp before sub
	# rbp+8: r11
	# rbp+16: r10
	# rbp+24: r9
	# rbp+32: r8
	# rbp+40: r15
	# rbp+48: r14
	# rbp+56: r13
	# rbp+64: r12
	# rbp+72: rbx
	# rbp+80: rbp
	# rbp+88: return address
	# rbp+96: alpha (double, 8 bytes)
	# rbp+104: beta
	# rbp+112: tmp
	# rbp+120: A
	# rbp+128: B
	# rbp+136: C
	# rbp+144: D

	# Actually, let me recount. 
	# push rbp, push rbx, push r12, push r13, push r14, push r15, push r8, push r9, push r10, push r11
	# That's 10 pushes. Each is 8 bytes. So rsp decreased by 80 from original.
	# After sub rsp, 16, total decrease is 96.
	# Original rsp was at the start. After 10 pushes, rsp = orig - 80.
	# After sub rsp, 16, rsp = orig - 96.
	# rbp = rsp = orig - 96.
	# So:
	# rbp+0: saved xmm7 (16 bytes? no, movaps stores 16 bytes each, but I stored 2 x 16 = 32 bytes)
	# Wait, I stored xmm6 at [rsp+8] and xmm7 at [rsp+0]. That's 16 bytes each, total 32 bytes.
	# So rbp+0 to rbp+31 is xmm7 and xmm6.
	# rbp+32: r11
	# rbp+40: r10
	# rbp+48: r9
	# rbp+56: r8
	# rbp+64: r15
	# rbp+72: r14
	# rbp+80: r13
	# rbp+88: r12
	# rbp+96: rbx
	# rbp+104: rbp
	# rbp+112: return address
	# rbp+120: alpha
	# rbp+128: beta
	# rbp+136: tmp
	# rbp+144: A
	# rbp+152: B
	# rbp+160: C
	# rbp+168: D

	mov rax, [rbp+120]    # ni
	mov rbx, [rbp+136]    # nj - wait, that's tmp. Let me recount.

	# I think I messed up the offsets. Let me be more careful.
	# The 10 pushes in order: rbp, rbx, r12, r13, r14, r15, r8, r9, r10, r11
	# After these 10 pushes, rsp = orig_rsp - 80
	# Then sub rsp, 16: rsp = orig_rsp - 96
	# rbp = rsp = orig_rsp - 96

	# Stack layout from rbp:
	# rbp+0:  xmm7 (16 bytes, from movaps [rsp+0], xmm7)
	# rbp+16: xmm6 (16 bytes, from movaps [rsp+8], xmm6) -> wait, [rsp+8] means 8 bytes above rsp
	# So rbp+0 to rbp+7: lower 8 bytes of xmm7
	# rbp+8 to rbp+15: upper 8 bytes of xmm7
	# rbp+16 to rbp+23: lower 8 bytes of xmm6
	# rbp+24 to rbp+31: upper 8 bytes of xmm6
	# rbp+32: saved r11
	# rbp+40: saved r10
	# rbp+48: saved r9
	# rbp+56: saved r8
	# rbp+64: saved r15
	# rbp+72: saved r14
	# rbp+80: saved r13
	# rbp+88: saved r12
	# rbp+96: saved rbx
	# rbp+104: saved rbp
	# rbp+112: return address
	# rbp+120: alpha (first 8 bytes of double)
	# rbp+128: beta
	# rbp+136: tmp
	# rbp+144: A
	# rbp+152: B
	# rbp+160: C
	# rbp+168: D

	mov rax, [rbp+120]    # ni
	mov rbx, [rbp+136]    # nj - NO, this is tmp!

	# I see the issue. Let me recount the pushes and the argument positions.
	# The function signature: mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
	# Arguments are passed on stack (beyond the 6 integer/pointer registers).
	# In x86-64 System V, the first 6 integer/pointer args are in rdi, rsi, rdx, rcx, r8, r9.
	# But this function has 11 parameters. The first 6 integer/pointer params go in registers, the rest on stack.
	# Wait, let me check: ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
	# alpha and beta are doubles, so they use xmm registers (xmm0, xmm1).
	# Integer/pointer args: ni, nj, nk, nl, tmp, A, B, C, D = 9 integer/pointer args.
	# First 6 go in: rdi, rsi, rdx, rcx, r8, r9
	# Remaining 3 on stack: tmp? No wait.
	
	# Actually, the calling convention says:
	# Integer/pointer args in order: rdi, rsi, rdx, rcx, r8, r9, then stack.
	# Floating point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7, then stack.
	
	# Let me re-examine. The parameters in order:
	# 1. ni (long) - integer
	# 2. nj (long) - integer
	# 3. nk (long) - integer
	# 4. nl (long) - integer
	# 5. alpha (double) - floating point
	# 6. beta (double) - floating point
	# 7. tmp (double*) - pointer
	# 8. A (const double*) - pointer
	# 9. B (const double*) - pointer
	# 10. C (const double*) - pointer
	# 11. D (double*) - pointer
	
	# Integer/pointer args in order: ni, nj, nk, nl, tmp, A, B, C, D (9 total)
	# First 6 in registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# Remaining 3 on stack: B, C, D (in order, so [rsp+8]=B, [rsp+16]=C, [rsp+24]=D)
	
	# Floating point args in order: alpha, beta (2 total)
	# First in xmm registers: xmm0=alpha, xmm1=beta
	
	# So on entry:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8 = tmp
	# r9 = A
	# [rsp+8] = B
	# [rsp+16] = C
	# [rsp+24] = D
	# xmm0 = alpha
	# xmm1 = beta

	# I was wrong before! The args are in registers, not all on stack.
	# Let me redo this properly.

	# First, let me save what I need and set up the frame properly.
	# I'll use the registers I have and load args correctly.

	# Restore the stack - actually I already pushed. Let me just extract args from where they are now.
	# After my pushes, the original stack args have moved. 
	# Original rsp = rbp + 96 (since rbp = orig_rsp - 96)
	# Original [orig_rsp+8] = B, [orig_rsp+16] = C, [orig_rsp+24] = D
	# orig_rsp = rbp + 96
	# So B is at rbp+96+8 = rbp+104
	# C is at rbp+96+16 = rbp+112
	# D is at rbp+96+24 = rbp+120

	# And the integer args were in rdi, rsi, rdx, rcx, r8, r9 which I saved.
	# rdi = ni (saved where? rdi is not saved in my pushes! I need to save rdi too or use a different approach)

	# I realize I need to save rdi, rsi, rdx, rcx as well, or extract args before overwriting.
	# Let me restart the function from scratch with a cleaner approach.

	# I'll just write a completely clean function.

	jmp .Lstart

	.size mm2, .-mm2

.Lstart:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r8
	push r9
	push r10
	push r11
	push rdi
	push rsi
	push rdx
	push rcx
	sub rsp, 16
	movaps [rsp+8], xmm6
	movaps [rsp+0], xmm7

	mov rbp, rsp

	# Original rsp = rbp + 128 (14 pushes * 8 = 112, plus sub rsp,16 = 128)
	# Args on stack:
	# [orig_rsp+8] = B, [orig_rsp+16] = C, [orig_rsp+24] = D
	# orig_rsp = rbp + 128
	# B at rbp+136, C at rbp+144, D at rbp+152

	# Args in registers (before saving):
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8 = tmp
	# r9 = A

	# After saving, I need to reload. Let me save to known locations.
	# I saved rdi at rbp+112 (13th push), rsi at rbp+104, rdx at rbp+96, rcx at rbp+88
	# r8 at rbp+80, r9 at rbp+72
	# r10 at rbp+64, r11 at rbp+56
	# r12 at rbp+48, r13 at rbp+40
	# r14 at rbp+32, r15 at rbp+24
	# rbx at rbp+16, rbp at rbp+8

	# Wait, let me recount. 14 pushes:
	# 1. push rbp
	# 2. push rbx
	# 3. push r12
	# 4. push r13
	# 5. push r14
	# 6. push r15
	# 7. push r8
	# 8. push r9
	# 9. push r10
	# 10. push r11
	# 11. push rdi
	# 12. push rsi
	# 13. push rdx
	# 14. push rcx
	# sub rsp, 16

	# After 14 pushes, rsp = orig_rsp - 112
	# After sub rsp, 16, rsp = orig_rsp - 128
	# rbp = orig_rsp - 128

	# Stack from rbp:
	# rbp+0 to rbp+7: xmm7 low
	# rbp+8 to rbp+15: xmm6 low (wait, I did movaps [rsp+8], xmm6 and movaps [rsp+0], xmm7)
	# So rbp+0 to rbp+15: xmm7
	# rbp+16 to rbp+31: xmm6
	# rbp+32: rcx
	# rbp+40: rdx
	# rbp+48: rsi
	# rbp+56: rdi
	# rbp+64: r11
	# rbp+72: r10
	# rbp+80: r9
	# rbp+88: r8
	# rbp+96: r15
	# rbp+104: r14
	# rbp+112: r13
	# rbp+120: r12
	# rbp+128: rbx
	# rbp+136: rbp (saved)
	# rbp+144: return address
	# rbp+152: B
	# rbp+160: C
	# rbp+168: D

	# Load args:
	mov rax, [rbp+56]    # ni (was in rdi)
	mov rbx, [rbp+48]    # nj (was in rsi)
	mov r12, [rbp+40]    # nk (was in rdx)
	mov r13, [rbp+32]    # nl (was in rcx)
	movapd xmm0, [rbp+56+128]  # Hmm, this is getting complicated.

	# Actually, xmm0 and xmm1 still have alpha and beta since I haven't modified them.
	# Let me just use them directly.
	# xmm0 = alpha, xmm1 = beta

	mov r14, [rbp+88]    # tmp (was in r8)
	mov r15, [rbp+80]    # A (was in r9)
	mov rsi, [rbp+152]   # B
	mov rdi, [rbp+160]   # C
	mov rdx, [rbp+168]   # D

	# Now:
	# rax = ni
	# rbx = nj
	# r12 = nk
	# r13 = nl
	# xmm0 = alpha
	# xmm1 = beta
	# r14 = tmp
	# r15 = A
	# rsi = B
	# rdi = C
	# rdx = D

	# Step 1: tmp = alpha * (A * B)
	# For i in 0..ni-1:
	#   For j in 0..nj-1:
	#     sum = 0
	#     For k in 0..nk-1:
	#       sum += A[i][k] * B[k][j]
	#     tmp[i][j] = alpha * sum

	mov r8, rax        # r8 = ni
	mov r9, 0          # i = 0

.Li_loop1:
	cmp r9, r8
	jge .Lstep1_done

	mov r10, r9
	imul r10, r12      # r10 = i * nk
	lea r11, [r15+r10*8]  # r11 = &A[i][0] (each double is 8 bytes)

	mov r10, r9
	imul r10, rbx      # r10 = i * nj
	lea r11, [r14+r10*8]  # r11 = &tmp[i][0]

	mov r10, 0         # j = 0
.Lj_loop1:
	cmp r10, rbx
	jge .Lnext_i1

	movq xmm2, 0       # sum = 0
	mov r11, 0         # k = 0

.Lk_loop1:
	cmp r11, r12
	jge .Lk_done1

	# A[i][k] = r15 + (i*nk + k) * 8
	mov r13r, r9
	imul r13r, r12
	add r13r, r11
	shl r13r, 3
	add r13r, r15
	movsd xmm3, [r13r]

	# B[k][j] = rsi + (k*nj + j) * 8
	mov r13r, r11
	imul r13r, rbx
	add r13r, r10
	shl r13r, 3
	add r13r, rsi
	movsd xmm4, [r13r]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r11
	jmp .Lk_loop1

.Lk_done1:
	mulsd xmm2, xmm0   # multiply by alpha

	# Store tmp[i][j]
	mov r13r, r9
	imul r13r, rbx
	add r13r, r10
	shl r13r, 3
	add r13r, r14
	movsd [r13r], xmm2

	inc r10
	jmp .Lj_loop1

.Lnext_i1:
	inc r9
	jmp .Li_loop1

.Lstep1_done:
	# Step 2: D = beta * D + tmp * C
	# For i in 0..ni-1:
	#   For l in 0..nl-1:
	#     sum = 0
	#     For j in 0..nj-1:
	#       sum += tmp[i][j] * C[j][l]
	#     D[i][l] = beta * D[i][l] + sum

	mov r8, rax        # r8 = ni
	mov r9, 0          # i = 0

.Li_loop2:
	cmp r9, r8
	jge .Lstep2_done

	mov r10, 0         # l = 0 (column of D, column of C)
.Ll_loop2:
	cmp r10, r13
	jge .Lnext_i2

	movq xmm2, 0       # sum = 0
	mov r11, 0         # j = 0

.Lj_loop2:
	cmp r11, rbx
	jge .Lj_done2

	# tmp[i][j] = r14 + (i*nj + j) * 8
	mov r12r, r9
	imul r12r, rbx
	add r12r, r11
	shl r12r, 3
	add r12r, r14
	movsd xmm3, [r12r]

	# C[j][l] = rdi + (j*nl + l) * 8
	mov r12r, r11
	imul r12r, r13
	add r12r, r10
	shl r12r, 3
	add r12r, rdi
	movsd xmm4, [r12r]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r11
	jmp .Lj_loop2

.Lj_done2:
	# D[i][l] = beta * D[i][l] + sum
	# D[i][l] = rdx + (i*nl + l) * 8
	mov r12r, r9
	imul r12r, r13
	add r12r, r10
	shl r12r, 3
	add r12r, rdx
	movsd xmm5, [r12r]
	mulsd xmm5, xmm1
	addsd xmm2, xmm5
	movsd [r12r], xmm2

	inc r10
	jmp .Ll_loop2

.Lnext_i2:
	inc r9
	jmp .Li_loop2

.Lstep2_done:
	movapd xmm7, [rsp+0]
	movapd xmm6, [rsp+8]
	leave
	ret

	.size mm2, .-mm2
