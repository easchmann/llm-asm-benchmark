	.globl mvt
	.text

mvt:
	# Arguments (System V AMD64):
	#   rdi = n
	#   rsi = x1
	#   rdx = x2
	#   rcx = y_1
	#   r8  = y_2
	#   r9  = A

	# ----------------------------------------------------------------
	# Loop 1: x1[i] += A[i*n + j] * y_1[j]
	# ----------------------------------------------------------------
	xor     eax, eax              # i = 0

.Lloop1_i:
	cmp     rax, rdi
	jge     .Lloop1_done

	mov     r10, rax
	imul    r10, rdi              # r10 = i * n
	lea     r11, [r9 + r10*8]     # r11 = &A[i*n]  (base of row i)

	movsd   xmm0, [rsi + rax*8]   # xmm0 = x1[i] (running sum)

	xor     r12d, r12d           # j = 0

.Lloop1_j:
	cmp     r12, rdi
	jge     .Lloop1_j_done

	movsd   xmm1, [r11 + r12*8]   # A[i*n + j]
	mulsd   xmm1, [rcx + r12*8]   # * y_1[j]
	addsd   xmm0, xmm1
	inc     r12
	jmp     .Lloop1_j

.Lloop1_j_done:
	movsd   [rsi + rax*8], xmm0
	inc     rax
	jmp     .Lloop1_i

.Lloop1_done:

	# ----------------------------------------------------------------
	# Loop 2: x2[i] += A[j*n + i] * y_2[j]
	# ----------------------------------------------------------------
	xor     eax, eax              # i = 0

.Lloop2_i:
	cmp     rax, rdi
	jge     .Ldone

	movsd   xmm0, [rdx + rax*8]   # xmm0 = x2[i] (running sum)

	xor     r12d, r12d           # j = 0

.Lloop2_j:
	cmp     r12, rdi
	jge     .Lloop2_j_done

	mov     r10, r12
	imul    r10, rdi              # r10 = j * n
	add     r10, rax              # r10 = j * n + i

	movsd   xmm1, [r9 + r10*8]   # A[j*n + i]
	mulsd   xmm1, [r8 + r12*8]   # * y_2[j]
	addsd   xmm0, xmm1
	inc     r12
	jmp     .Lloop2_j

.Lloop2_j_done:
	movsd   [rdx + rax*8], xmm0
	inc     rax
	jmp     .Lloop2_i

.Ldone:
	ret
