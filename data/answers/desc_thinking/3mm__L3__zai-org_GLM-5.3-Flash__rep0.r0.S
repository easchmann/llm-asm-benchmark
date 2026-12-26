# mm3: G = (A*B) * (C*D)
#   E = A * B   (ni x nj)
#   F = C * D   (nj x nl)
#   G = E * F   (ni x nl)
	.text
	.globl mm3
mm3:
	push rbp
	mov rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	sub rsp, 32

	# save scalars that live in scratch registers
	mov [rbp-16], rcx        # nl
	mov [rbp-24], r8         # nm

	vpxor xmm15, xmm15, xmm15   # zero vector (ymm15 = 0)

	# ---------------- Phase 1: E = A * B ----------------
	mov r14, [rbp+24]        # B base
	xor ebx, ebx             # i = 0
	mov r12, r9              # E row pointer (row i)
	mov r13, [rbp+16]        # A row pointer (row i)

.Lp1_i:
	cmp rbx, rdi
	jae .Lp1_done

	# zero E row (nj doubles)
	lea r11, [r12 + 8*rsi]
	mov rax, r12
.Lz1v:
	mov r10, r11
	sub r10, rax
	cmp r10, 32
	jb .Lz1t
	vmovupd [rax], ymm15
	add rax, 32
	jmp .Lz1v
.Lz1t:
	cmp rax, r11
	jae .Lp1_zeroed
	vmovsd [rax], xmm15
	add rax, 8
	jmp .Lz1t
.Lp1_zeroed:

	xor ecx, ecx             # k = 0 ; rdx = nk
.Lp1_k:
	cmp rcx, rdx
	jae .Lp1_kdone
	vbroadcastsd ymm0, [r13 + 8*rcx]     # a = A[i][k]
	mov rax, rcx
	imul rax, rdx
	lea rax, [r14 + 8*rax]               # B row k
	mov r11, rsi
	and r11, -4                          # vector count
	xor r10d, r10d                       # j = 0
.Lp1_v:
	cmp r10, r11
	jae .Lp1_t
	vmovupd ymm1, [rax + 8*r10]          # B[k][j..j+3]
	vmovupd ymm2, [r12 + 8*r10]          # E[i][j..j+3]
	vfmadd231pd ymm2, ymm0, ymm1
	vmovupd [r12 + 8*r10], ymm2
	add r10, 4
	jmp .Lp1_v
.Lp1_t:
	cmp r10, rsi
	jae .Lp1_knext
	vmovsd xmm1, [r12 + 8*r10]
	vfmadd231sd xmm1, xmm0, [rax + 8*r10]
	vmovsd [r12 + 8*r10], xmm1
	inc r10
	jmp .Lp1_t
.Lp1_knext:
	inc rcx
	jmp .Lp1_k
.Lp1_kdone:
	lea r12, [r12 + 8*rsi]   # E += nj
	lea r13, [r13 + 8*rdx]   # A += nk
	inc rbx
	jmp .Lp1_i
.Lp1_done:

	# ---------------- Phase 2: F = C * D ----------------
	mov r12, [rbp+32]        # F base
	mov r13, [rbp+40]        # C base
	mov r14, [rbp+48]        # D base
	mov rdx, [rbp-24]        # rdx = nm
	xor ebx, ebx             # j = 0 ; rsi = nj
.Lp2_i:
	cmp rbx, rsi
	jae .Lp2_done

	# zero F row (nl doubles)
	mov rax, [rbp-16]
	lea r11, [r12 + 8*rax]
	mov rax, r12
.Lz2v:
	mov r10, r11
	sub r10, rax
	cmp r10, 32
	jb .Lz2t
	vmovupd [rax], ymm15
	add rax, 32
	jmp .Lz2v
.Lz2t:
	cmp rax, r11
	jae .Lp2_zeroed
	vmovsd [rax], xmm15
	add rax, 8
	jmp .Lz2t
.Lp2_zeroed:

	xor ecx, ecx             # m = 0
.Lp2_m:
	cmp rcx, rdx
	jae .Lp2_mdone
	vbroadcastsd ymm0, [r13 + 8*rcx]     # c = C[j][m]
	mov rax, rcx
	imul rax, rdx
	lea rax, [r14 + 8*rax]               # D row m
	mov r11, [rbp-16]
	and r11, -4
	xor r10d, r10d                       # l = 0
.Lp2_v:
	cmp r10, r11
	jae .Lp2_t
	vmovupd ymm1, [rax + 8*r10]
	vmovupd ymm2, [r12 + 8*r10]
	vfmadd231pd ymm2, ymm0, ymm1
	vmovupd [r12 + 8*r10], ymm2
	add r10, 4
	jmp .Lp2_v
.Lp2_t:
	cmp r10, [rbp-16]
	jae .Lp2_mnext
	vmovsd xmm1, [r12 + 8*r10]
	vfmadd231sd xmm1, xmm0, [rax + 8*r10]
	vmovsd [r12 + 8*r10], xmm1
	inc r10
	jmp .Lp2_t
.Lp2_mnext:
	inc rcx
	jmp .Lp2_m
.Lp2_mdone:
	mov rax, [rbp-16]
	lea r12, [r12 + 8*rax]   # F += nl
	lea r13, [r13 + 8*rdx]   # C += nm
	inc rbx
	jmp .Lp2_i
.Lp2_done:

	# ---------------- Phase 3: G = E * F ----------------
	mov r12, [rbp+56]        # G base
	mov r13, r9              # E base
	mov r14, [rbp+32]        # F base
	mov rdx, [rbp-16]        # rdx = nl
	xor ebx, ebx             # i = 0 ; rsi = nj ; rdi = ni
.Lp3_i:
	cmp rbx, rdi
	jae .Lp3_done

	# zero G row (nl doubles)
	lea r11, [r12 + 8*rdx]
	mov rax, r12
.Lz3v:
	mov r10, r11
	sub r10, rax
	cmp r10, 32
	jb .Lz3t
	vmovupd [rax], ymm15
	add rax, 32
	jmp .Lz3v
.Lz3t:
	cmp rax, r11
	jae .Lp3_zeroed
	vmovsd [rax], xmm15
	add rax, 8
	jmp .Lz3t
.Lp3_zeroed:

	xor ecx, ecx             # k = 0
.Lp3_k:
	cmp rcx, rsi
	jae .Lp3_kdone
	vbroadcastsd ymm0, [r13 + 8*rcx]     # e = E[i][k]
	mov rax, rcx
	imul rax, rsi
	lea rax, [r14 + 8*rax]               # F row k
	mov r11, rdx
	and r11, -4
	xor r10d, r10d                       # l = 0
.Lp3_v:
	cmp r10, r11
	jae .Lp3_t
	vmovupd ymm1, [rax + 8*r10]
	vmovupd ymm2, [r12 + 8*r10]
	vfmadd231pd ymm2, ymm0, ymm1
	vmovupd [r12 + 8*r10], ymm2
	add r10, 4
	jmp .Lp3_v
.Lp3_t:
	cmp r10, rdx
	jae .Lp3_knext
	vmovsd xmm1, [r12 + 8*r10]
	vfmadd231sd xmm1, xmm0, [rax + 8*r10]
	vmovsd [r12 + 8*r10], xmm1
	inc r10
	jmp .Lp3_t
.Lp3_knext:
	inc rcx
	jmp .Lp3_k
.Lp3_kdone:
	lea r12, [r12 + 8*rdx]   # G += nl
	lea r13, [r13 + 8*rsi]   # E += nj
	inc rbx
	jmp .Lp3_i
.Lp3_done:

	vzeroupper
	add rsp, 32
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret
