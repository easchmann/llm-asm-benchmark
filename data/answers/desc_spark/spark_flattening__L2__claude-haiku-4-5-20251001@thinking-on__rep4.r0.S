.text
.globl spark_flattening
spark_flattening:
    test rdi, rdi
    jle .L_return
    
    push rbx
    push r12
    push r13
    push r14
    
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    
    xor rbx, rbx
    
.L_loop_i:
    cmp rbx, r12
    jge .L_done_loop
    
    sub rsp, 24
    
    mov rax, rbx
    dec rax
    call .L_compute_f
    movsd [rsp], xmm0
    
    mov rax, rbx
    call .L_compute_f
    movsd [rsp + 8], xmm0
    
    mov rax, rbx
    inc rax
    call .L_compute_f
    movsd [rsp + 16], xmm0
    
    movsd xmm0, [rsp]
    minsd xmm0, [rsp + 8]
    minsd xmm0, [rsp + 16]
    
    movsd [r14 + rbx * 8], xmm0
    
    add rsp, 24
    inc rbx
    jmp .L_loop_i
    
.L_done_loop:
    pop r14
    pop r13
    pop r12
    pop rbx
    
.L_return:
    ret

.L_compute_f:
    lea rcx, [rax * 8]
    sub rcx, rax
    add rcx, 21
    
    lea rdx, [rcx - 14]
    lea rsi, [rcx - 7]
    lea rdi, [rcx + 7]
    lea r8, [rcx + 14]
    
    movsd xmm0, [r13 + rdi + 4]
    subsd xmm0, [r13 + rsi + 4]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1
    movsd xmm2, xmm0
    
    movsd xmm3, [r13 + r8 + 4]
    subsd xmm3, [r13 + rdx + 4]
    xorpd xmm4, xmm4
    subsd xmm4, xmm3
    maxsd xmm3, xmm4
    maxsd xmm3, [rip + .LC_eta]
    
    movsd xmm0, xmm2
    divsd xmm0, xmm3
    movsd xmm1, xmm0
    
    movsd xmm4, [r13 + rcx + 20]
    movsd xmm5, [r13 + rcx + 4]
    mulsd xmm4, xmm5
    movsd xmm3, xmm2
    divsd xmm3, xmm4
    
    movsd xmm4, [rip + .LC_085]
    subsd xmm4, xmm1
    divsd xmm4, [rip + .LC_01]
    minsd xmm4, [rip + .LC_1]
    maxsd xmm4, [rip + .LC_0]
    movsd xmm0, xmm4
    
    movsd xmm5, [r13 + rdi + 1]
    movsd xmm6, [r13 + rsi + 1]
    comisd xmm5, xmm6
    jnb .L_compute_f_else
    
    movsd xmm4, [rip + .LC_075]
    subsd xmm4, xmm3
    divsd xmm4, [rip + .LC_05]
    minsd xmm4, [rip + .LC_1]
    maxsd xmm0, xmm4
    ret
    
.L_compute_f_else:
    movsd xmm0, [rip + .LC_1]
    ret

.section .rodata
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_01: .double 0.1
.LC_05: .double 0.5
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_eta: .double 1e-99
