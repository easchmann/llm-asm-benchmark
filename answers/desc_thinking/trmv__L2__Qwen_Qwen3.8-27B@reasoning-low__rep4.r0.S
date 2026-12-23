    .globl trmv
    .text
    .p2align 4
    .type trmv, @function

trmv:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r11, rdi            # r11 = n
    xor ebx, ebx            # ebx = i = 0
    jmp .outer_check

.outer_loop:
    # &L[i][0] = L + i * n * 8
    mov r13, rbx
    imul r13, r11
    shl r13, 3
    lea r12, [rsi + r13]   # r12 = &L[i][0]

    mov r14, rdx            # r14 = x (base, same for every row)
    mov r15, rbx
    inc r15                 # r15 = len = i + 1

    vxorpd ymm0, ymm0, ymm0
    vxorpd ymm1, ymm1, ymm1
    vxorpd ymm2, ymm2, ymm2
    vxorpd ymm3, ymm3, ymm3

    # Main loop: 16 elements per iteration (4 groups of 4 doubles)
    mov rax, r15
    shr rax, 4
    jz .post_main

.body:
    vmovupd ymm4, [r12]
    add r12, 32
    vmovupd ymm5, [r14]
    add r14, 32
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm4

    vmovupd ymm4, [r12]
    add r12, 32
    vmovupd ymm5, [r14]
    add r14, 32
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm1, ymm1, ymm4

    vmovupd ymm4, [r12]
    add r12, 32
    vmovupd ymm5, [r14]
    add r14, 32
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm2, ymm2, ymm4

    vmovupd ymm4, [r12]
    add r12, 32
    vmovupd ymm5, [r14]
    add r14, 32
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm3, ymm3, ymm4

    dec rax
    jnz .body

.post_main:
    # Scalar tail: up to 15 remaining elements
    mov rax, r15
    and rax, 15
    jz .combine

.tail:
    movsd xmm4, [r12]
    add r12, 8
    movsd xmm5, [r14]
    add r14, 8
    mulsd xmm4, xmm4, xmm5
    addsd xmm0, xmm4
    dec rax
    jnz .tail

.combine:
    # Sum the four accumulators
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm2, ymm2, ymm3
    vaddpd ymm0, ymm0, ymm2

    # Extract upper 128 bits, then zero YMM
    vextractf128 xmm1, ymm0, 1
    vzeroupper

    # Horizontal reduction: xmm0=[s0,s1], xmm1=[s2,s3]
    vmovhlps xmm2, xmm1, xmm1
    addsd xmm1, xmm1, xmm2       # xmm1 = s2+s3

    vmovhlps xmm2, xmm0, xmm0
    addsd xmm0, xmm0, xmm2       # xmm0 = s0+s1
    addsd xmm0, xmm0, xmm1       # xmm0 = total

    movsd [rcx], xmm0
    add rcx, 8

    inc ebx
    cmp ebx, r11
    jl .outer_loop
    jmp .exit

.outer_check:
    cmp ebx, r11
    jge .exit
    jmp .outer_loop

.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size trmv, .-trmv
