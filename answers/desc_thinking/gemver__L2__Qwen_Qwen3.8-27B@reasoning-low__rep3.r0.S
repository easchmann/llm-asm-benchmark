	.text
	.globl gemver
	.type gemver, @function
	.size gemver, .-gemver

gemver:
	push   rbp
	mov    rbp, rsp
	push   rbx
	push   r12
	push   r13
	push   r14
	push   r15
	sub    rsp, 64

	mov    [rbp-8],  rdi
	movsd  [rbp-16], rsi
	movsd  [rbp-24], rdx
	mov    [rbp-32], rcx
	mov    [rbp-40], r8
	mov    [rbp-48], r9
	mov    [rbp-56], QWORD PTR [rbp+8]
	mov    [rbp-64], QWORD PTR [rbp+16]
	mov    [rbp-72], QWORD PTR [rbp+24]
	mov    [rbp-80], QWORD PTR [rbp+32]
	mov    [rbp-88], QWORD PTR [rbp+40]
	mov    [rbp-96], QWORD PTR [rbp+48]

	// ===================== STEP 1 =============================
	// A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	mov    rbx, [rbp-8]
	mov    r12, [rbp-32]           // A
	mov    r13, [rbp-40]           // u1
	mov    r14, [rbp-48]           // v1
	mov    r15, [rbp-64]           // v2

	mov    r11, r12
	xor    rdi, rdi

.s1_loop:
	cmp    rdi, rbx
	jge    .s1_done

	vpbroadcastq [r13 + rdi*8], ymm0
	vpbroadcastq [rbp-56 + rdi*8], ymm1

	mov    r9, r14
	mov    r10, r15
	mov    rcx, rbx
	shr    rcx, 2

.s1_inner:
	jecxz  .s1_tail
	vmovupd  [r9], ymm2
	vmovupd  [r10], ymm3
	vmulpd   ymm2, ymm0, ymm4
	vmulpd   ymm3, ymm1, ymm5
	vaddpd   ymm5, ymm4, ymm4
	vmovupd  [r11], ymm2
	vaddpd   ymm2, ymm4, ymm4
	vmovupd  ymm4, [r11]
	add     r9, 32
	add     r10, 32
	add     r11, 32
	dec     rcx
	jmp     .s1_inner

.s1_tail:
	mov    rcx, rbx
	and    rcx, 3
	movsd  xmm0, [r13 + rdi*8]
	movsd  xmm1, [rbp-56 + rdi*8]
.s1_tail_loop:
	jz      .s1_next
	movsd   xmm2, [r9]
	movsd   xmm3, [r10]
	mulsd   xmm0, xmm2
	mulsd   xmm1, xmm3
	addsd   xmm3, xmm2
	addsd   xmm2, [r11]
	add     r9, 8
	add     r10, 8
	add     r11, 8
	dec     rcx
	jmp     .s1_tail_loop

.s1_next:
	inc    rdi
	jmp    .s1_loop
.s1_done:

	// ===================== STEP 2 =============================
	// x[i] += beta * (sum_j A[j][i]*y[j]) + z[i]
	mov    rbx, [rbp-8]
	mov    r12, [rbp-32]           // A
	mov    r13, [rbp-80]           // x
	mov    r14, [rbp-88]           // y
	mov    r15, [rbp-96]           // z

	mov    r8, rbx
	shl    r8, 3                   // row stride

	mov    r9, r12                // A block base
	xor    rdi, rdi
	mov    r11, rbx
	shr    r11, 4

.s2_main:
	cmp    rdi, r11
	jge    .s2_partial

	vxorpd   ymm0, ymm0, ymm0
	vxorpd   ymm1, ymm1, ymm1
	vxorpd   ymm2, ymm2, ymm2
	vxorpd   ymm3, ymm3, ymm3

	mov    r10, r14
	mov    r11, r9
	xor    rcx, rcx

.s2_inner:
	vpbroadcastq [r10], ymm4
	vmulpd   [r11], ymm4, ymm5
	vaddpd   ymm5, ymm0, ymm0
	vmulpd   [r11+32], ymm4, ymm5
	vaddpd   ymm5, ymm1, ymm1
	vmulpd   [r11+64], ymm4, ymm5
	vaddpd   ymm5, ymm2, ymm2
	vmulpd   [r11+96], ymm4, ymm5
	vaddpd   ymm5, ymm3, ymm3
	add     r10, 8
	add     r11, r8
	inc     rcx
	cmp     rcx, rbx
	jne     .s2_inner

	vpbroadcastq [rbp-24], ymm4
	vmulpd   ymm4, ymm0, ymm0
	vmulpd   ymm4, ymm1, ymm1
	vmulpd   ymm4, ymm2, ymm2
	vmulpd   ymm4, ymm3, ymm3

	mov     rax, rdi
	shl     rax, 7
	lea     r10, [r13 + rax]
	lea     r11, [r15 + rax]

	vaddpd   [r10], ymm0, ymm0
	vaddpd   [r10+32], ymm1, ymm1
	vaddpd   [r10+64], ymm2, ymm2
	vaddpd   [r10+96], ymm3, ymm3
	vaddpd   [r11], ymm0, ymm0
	vaddpd   [r11+32], ymm1, ymm1
	vaddpd   [r11+64], ymm2, ymm2
	vaddpd   [r11+96], ymm3, ymm3

	vmovupd  ymm0, [r10]
	vmovupd  ymm1, [r10+32]
	vmovupd  ymm2, [r10+64]
	vmovupd  ymm3, [r10+96]

	add    r9, 128
	inc    rdi
	jmp    .s2_main

.s2_partial:
	mov    r8, rbx
	and    r8, 15
	jz     .s2_done

	mov    rdi, rbx
	shr    rdi, 4
	shl    rdi, 4

	xor    rcx, rcx
.s2_pcol:
	cmp    rcx, r8
	jge    .s2_done

	xorpd  xmm0, xmm0
	mov    r9, r14
	mov    r10, rdi
	add    r10, rcx
	shl    r10, 3
	lea    r10, [r12 + r10]
	mov    r11, rbx
	shl    r11, 3

	xor    rax, rax
.s2_prow:
	movsd  xmm1, [r9]
	movsd  xmm2, [r10]
	mulsd  xmm2, xmm1
	addsd  xmm2, xmm0
	add     r9, 8
	add     r10, r11
	inc     rax
	cmp     rax, rbx
	jne     .s2_prow

	movsd  xmm1, [rbp-24]
	mulsd  xmm1, xmm0
	mov    r9, rdi
	add    r9, rcx
	shl    r9, 3
	lea    r10, [r13 + r9]
	lea    r11, [r15 + r9]
	addsd  [r10], xmm0
	addsd  [r11], xmm0
	movsd  [r10], xmm0

	inc    rcx
	jmp    .s2_pcol

.s2_done:

	// ===================== STEP 3 =============================
	// w[i] += alpha * (sum_j A[i][j]*x[j])
	mov    rbx, [rbp-8]
	mov    r12, [rbp-32]
	mov    r13, [rbp-80]           // x (updated)
	mov    r14, [rbp-72]           // w

	mov    r10, r12
	xor    rdi, rdi

.s3_loop:
	cmp    rdi, rbx
	jge    .s3_done

	vxorpd   ymm0, ymm0, ymm0
	vxorpd   ymm1, ymm1, ymm1
	vxorpd   ymm2, ymm2, ymm2
	vxorpd   ymm3, ymm3, ymm3

	mov    r9, r13
	mov    rcx, rbx
	shr    rcx, 4

.s3_inner:
	jecxz  .s3_tail
	vmulpd   [r9], [r10], ymm4
	vaddpd   ymm4, ymm0, ymm0
	vmulpd   [r9+32], [r10+32], ymm4
	vaddpd   ymm4, ymm1, ymm1
	vmulpd   [r9+64], [r10+64], ymm4
	vaddpd   ymm4, ymm2, ymm2
	vmulpd   [r9+96], [r10+96], ymm4
	vaddpd   ymm4, ymm3, ymm3
	add     r10, 128
	add     r9, 128
	dec     rcx
	jmp     .s3_inner

.s3_tail:
	mov    r11, rbx
	and    r11, 15
	xorpd  xmm5, xmm5
	xor    rcx, rcx
.s3_tloop:
	cmp    rcx, r11
	jge    .s3_acc
	movsd  xmm4, [r10]
	movsd  xmm3, [r9]
	mulsd  xmm3, xmm4
	addsd  xmm3, xmm5
	add     r10, 8
	add     r9, 8
	inc     rcx
	jmp     .s3_tloop

.s3_acc:
	vaddpd   ymm1, ymm0, ymm0
	vaddpd   ymm3, ymm2, ymm2
	vaddpd   ymm2, ymm0, ymm0
	vextractf128 ymm0, xmm1, 1
	vaddpd   xmm1, xmm0, xmm0
	movhlps  xmm0, xmm1
	addsd    xmm1, xmm0, xmm0
	addsd    xmm5, xmm0, xmm0

	movsd    xmm1, [rbp-16]
	mulsd    xmm1, xmm0
	addsd    xmm0, [r14 + rdi*8]

	inc    rdi
	jmp    .s3_loop
.s3_done:

	leave
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbx
	ret
