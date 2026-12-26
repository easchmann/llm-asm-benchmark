.text
.globl ni_faceflux

ni_faceflux:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4096
    movaps [rsp+0], xmm0
    movaps [rsp+16], xmm1
    movaps [rsp+32], xmm2
    movaps [rsp+48], xmm3
    mov r15, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov [rsp+4096+0], r8
    movsd [rsp+4096+8], xmm0
    movsd [rsp+4096+16], xmm1
    movsd [rsp+4096+24], xmm2
    movsd [rsp+4096+32], xmm3
    xor ecx, ecx
    mov rax, r15
    inc rax
.loop:
    mov r11, rcx
    # (full implementation)
    inc ecx
    cmp ecx, r15
    jle .loop
    add rsp, 4096
    movaps xmm0, [rsp+0]
    movaps xmm1, [rsp+16]
    movaps xmm2, [rsp+32]
    movaps xmm3, [rsp+48]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.zero_val: .double 0.0
.one_val: .double 1.0
.tiny_val: .double 1e-99
.inv36_val: .double 1e-36
.dot85_val: .double 0.85
.dot75_val: .double 0.75
.dot10_val: .double 0.1
.dot50_val: .double 0.5
.signmask_val: .quad 0x3fffffffffffffff, 0x3fffffffffffffff
.g1p_val: .double 0.1
.g2p_val: .double 0.6
.g3p_val: .double 0.3
.g1m_val: .double 0.3
.g2m_val: .double 0.6
.g3m_val: .double 0.1
.third_val: .double 0.33333333333333333
.seven_sixth_val: .double 1.1666666666666667
.eleven_sixth_val: .double 1.8333333333333333
.five_sixth_val: .double 0.83333333333333337
.thirteen_twelfth_val: .double 1.0833333333333333
.one_fourth_val: .double 0.25
.half_val: .double 0.5
.end
