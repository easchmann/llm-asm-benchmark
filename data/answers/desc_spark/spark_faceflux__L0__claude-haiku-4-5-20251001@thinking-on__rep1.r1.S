.section .rodata
.align 8
const_0: .double 0.0
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_m1: .double -1.0
const_13_12: .double 1.08333333333333
const_025: .double 0.25
const_085: .double 0.85
const_075: .double 0.75
const_010: .double 0.1
const_060: .double 0.6
const_030: .double 0.3
const_1e99: .double 1e-99
const_1e36: .double 1e-36
const_05: .double 0.5
const_2_6: .double 0.333333333333333
const_m7_6: .double -1.166666666666667
const_11_6: .double 1.833333333333333
const_m1_6: .double -0.166666666666667
const_5_6: .double 0.833333333333333

.section .text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1024
    
    mov r12, rdi              # r12 = n
    mov r13, rsi              # r13 = q
    mov r14, rdx              # r14 = shock
    mov rbx, rcx              # rbx = hybrid
    mov r15, [rbp+16]         # r15 = flux (9th arg)
    
    movsd [rbp-8], xmm0       # tiny
    movsd [rbp-16], xmm1      # smalldens
    movsd [rbp-24], xmm2      # smallpres
    movsd [rbp-32], xmm3      # cvisc
    
    lea rdi, [rsp]
    xor rax, rax
    mov rcx, 7
.init_loop:
    mov qword [rdi], 0
    add rdi, 8
    loop .init_loop
    
    mov r8, -1
.main_loop:
    cmp r8, r12
    jg .main_loop_end
    
    mov rdi, r13
    mov rsi, r8
    call .flattening_func
    
    mov rdi, r13
    mov rsi, r8
    lea r9, [rsp+56]
    lea rcx, [rsp+112]
    mov rdx, [rbp-16]
    mov r10, [rbp-24]
    call .reconstruct_func
    
    cmp r8, 0
    jl .skip_riemann
    
    lea rdi, [rsp]
    lea rsi, [rsp+56]
    mov rdx, r8
    mov rcx, [rbp-8]
    mov r10, [rbp-32]
    mov r11, rbx
    call .riemann_func
    
.skip_riemann:
    lea rsi, [rsp+112]
    lea rdi, [rsp]
    mov rcx, 7
.copy_loop:
    movsd rax, [rsi]
    movsd [rdi], rax
    add rsi, 8
    add rdi, 8
    loop .copy_loop
    
    inc r8
    jmp .main_loop
    
.main_loop_end:
    add rsp, 1024
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.flattening_func:
    push rbp
    mov rbp, rsp
    sub rsp, 128
    movsd xmm15, [rip+const_1]
    mov r8, rsi
    sub r8, 1
.flat_loop:
    cmp r8, rsi
    jg .flat_ret
    add r8, 1
    cmp r8, rsi
    jg .flat_loop
    sub r8, 1
    
    mov rax, r8
    add rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm0, [rdi+rax*8+32]
    
    mov rax, r8
    sub rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm1, [rdi+rax*8+32]
    subsd xmm0, xmm1
    
    mov rax, r8
    add rax, 2
    add rax, 4
    imul rax, 7
    movsd xmm2, [rdi+rax*8+32]
    
    mov rax, r8
    sub rax, 2
    add rax, 4
    imul rax, 7
    movsd xmm3, [rdi+rax*8+32]
    subsd xmm2, xmm3
    
    movsd xmm4, xmm0
    mulsd xmm4, xmm4
    movsd xmm5, xmm2
    mulsd xmm5, xmm5
    cmpsd xmm5, [rip+const_1e99]
    movsd xmm5, xmm2
    minsd xmm5, [rip+const_1e99]
    divsd xmm4, xmm5
    
    mov rax, r8
    add rax, 4
    imul rax, 7
    movsd xmm5, [rdi+rax*8+40]
    movsd xmm6, [rdi+rax*8+32]
    mulsd xmm5, xmm6
    divsd xmm0, xmm5
    
    movsd xmm1, [rip+const_085]
    subsd xmm1, xmm4
    movsd xmm2, [rip+const_085]
    subsd xmm2, [rip+const_075]
    divsd xmm1, xmm2
    minsd xmm1, [rip+const_1]
    maxsd xmm1, [rip+const_0]
    
    mov rax, r8
    add rax, 4
    imul rax, 7
    movsd xmm2, [rdi+rax*8+8]
    mov rax, r8
    sub rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm3, [rdi+rax*8+8]
    cmpsd xmm2, xmm3
    
    movsd xmm4, [rip+const_075]
    subsd xmm4, xmm0
    movsd xmm5, [rip+const_075]
    subsd xmm5, [rip+const_025]
    divsd xmm4, xmm5
    minsd xmm4, [rip+const_1]
    maxsd xmm4, [rip+const_0]
    maxsd xmm1, xmm4
    
    minsd xmm15, xmm1
    inc r8
    jmp .flat_loop
    
.flat_ret:
    movsd xmm0, xmm15
    add rsp, 128
    pop rbp
    ret

.reconstruct_func:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    
    xor r10, r10
.recon_loop:
    cmp r10, 7
    jge .recon_done
    
    mov r11, rsi
    sub r11, 2
    add r11, 4
    imul r11, 7
    add r11, r10
    movsd xmm4, [rdi+r11*8]
    
    mov r11, rsi
    sub r11, 1
    add r11, 4
    imul r11, 7
    add r11, r10
    movsd xmm5, [rdi+r11*8]
    
    mov r11, rsi
    add r11, 4
    imul r11, 7
    add r11, r10
    movsd xmm6, [rdi+r11*8]
    
    mov r11, rsi
    add r11, 1
    add r11, 4
    imul r11, 7
    add r11, r10
    movsd xmm7, [rdi+r11*8]
    
    mov r11, rsi
    add r11, 2
    add r11, 4
    imul r11, 7
    add r11, r10
    movsd xmm8, [rdi+r11*8]
    
    movsd xmm0, xmm4
    movapd xmm1, xmm5
    movapd xmm2, xmm6
    movapd xmm3, xmm7
    
    subsd xmm1, xmm0
    subsd xmm1, xmm0
    addsd xmm1, xmm2
    
    subsd xmm0, xmm1
    subsd xmm0, xmm1
    subsd xmm0, xmm1
    addsd xmm0, xmm2
    
    movsd [rsp], xmm6
    movsd [rsp+8], xmm6
    
    inc r10
    jmp .recon_loop
    
.recon_done:
    mov rax, [rsp+8]
    mov rdx, [rbp-16]
    cmp rax, rdx
    jl .skip_dens_p
    mov [r9], rdx
.skip_dens_p:
    mov rax, [rsp+40]
    mov rdx, [rbp-24]
    cmp rax, rdx
    jl .skip_pres_p
    mov [rcx+32], rdx
.skip_pres_p:
    
    add rsp, 256
    pop rbp
    ret

.riemann_func:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    
    mov [rsp+200], rdi
    mov [rsp+208], rsi
    mov [rsp+216], rdx
    movsd [rsp+224], xmm0
    mov [rsp+232], r11
    
    movsd xmm4, [rdi]
    movsd xmm5, [rdi+8]
    movsd xmm6, [rdi+32]
    
    movsd xmm7, [rsi]
    movsd xmm8, [rsi+8]
    movsd xmm9, [rsi+32]
    
    movsd xmm0, [rdi+40]
    mulsd xmm0, xmm6
    divsd xmm0, xmm4
    sqrtsd xmm0, xmm0
    
    movsd xmm1, xmm5
    subsd xmm1, xmm0
    
    movsd xmm2, [rsi+40]
    mulsd xmm2, xmm9
    divsd xmm2, xmm7
    sqrtsd xmm2, xmm2
    
    movsd xmm3, xmm8
    addsd xmm3, xmm2
    
    movsd xmm0, xmm4
    mulsd xmm0, xmm5
    mov rax, [rsp+216]
    imul rax, 5
    movsd [r15+rax*8], xmm0
    
    movsd xmm0, xmm1
    movapd xmm0, xmm5
    mulsd xmm0, xmm5
    mulsd xmm0, xmm4
    addsd xmm0, xmm6
    mov rax, [rsp+216]
    imul rax, 5
    movsd [r15+rax*8+8], xmm0
    
    xor rax, rax
    mov [r15+rax*8+16], rax
    mov [r15+rax*8+24], rax
    
    movsd xmm0, [rdi+48]
    addsd xmm0, xmm6
    mulsd xmm0, xmm5
    mov rax, [rsp+216]
    imul rax, 5
    movsd [r15+rax*8+32], xmm0
    
    add rsp, 256
    pop rbp
    ret
