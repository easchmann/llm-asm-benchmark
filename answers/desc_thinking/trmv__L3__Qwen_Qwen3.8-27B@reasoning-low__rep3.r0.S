	.text
	.globl trmv
	.type trmv, @function

trmv:
    push r12
    push r13

    test rdi, rdi
    je .Ldone

    mov r12, rdi        ; r12 = n
    xor r8, r8          ; r8 = row index i

.Louter:
    ; Row i: y[i] = dot(L[i*n .. i*n+i], x[0 .. i])
    mov r9, r8
    imul r9, r12        ; r9 = i * n
    lea r9, [rsi + r9*8]  ; r9 = &L[i*n]

    mov r10, rdx        ; r10 = &x[0]
    mov r11, r8
    inc r11             ; r11 = i+1 (dot product length)

    mov r13, r11
    shr r13, 2          ; r13 = number of 4-element groups

    xorps ymm0, ymm0
    xorps ymm1, ymm1
    xorps ymm2, ymm2
    xorps ymm3, ymm3

    test r13, r13
    jz .Ltail

.Lvec:
    vmovupd ymm4, [r9]
    vmulpd  ymm4, ymm4, [r10]
    vaddpd  ymm0, ymm0, ymm4

    vmovupd ymm5, [r9+32]
    vmulpd  ymm5, ymm5, [r10+32]
    vaddpd  ymm1, ymm1, ymm5

    vmovupd ymm6, [r9+64]
    vmulpd  ymm6, ymm6, [r10+64]
    vaddpd  ymm2, ymm2, ymm6

    vmovupd ymm7, [r9+96]
    vmulpd  ymm7, ymm7, [r10+96]
    vaddpd  ymm3, ymm3, ymm7

    add r9, 128
    add r10, 128
    dec r13
    jnz .Lvec

.Ltail:
    ; Horizontal-sum the four ymm accumulators into xmm0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    vextractf128 xmm1, ymm0, 1
    addpd   xmm0, xmm1
    shufpd  xmm1, xmm0, xmm0, 1
    addsd   xmm0, xmm1
    ; xmm0[0] now holds the sum of all vector products

    ; Add remaining 0–3 scalar elements
    mov r13, r11
    and r13, 3
    test r13, r13
    jz .Lstore

.Ltail_loop:
    vmovsd xmm1, [r9]
    vmulsd xmm1, xmm1, [r10]
    vaddsd xmm0, xmm0, xmm1
    add r9, 8
    add r10, 8
    dec r13
    jnz .Ltail_loop

.Lstore:
    vmovsd [rcx + r8*8], xmm0

    inc r8
    cmp r8, r12
    jb .Louter

.Ldone:
    pop r13
    pop r12
    ret

	.size trmv, .-trmv
