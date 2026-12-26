.section .rodata
.align 8
const_6: .double 6.0

.section .text
.align 16
.globl cg

cg:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi           # nx
    mov r13, rsi           # ny
    mov r14, rdx           # nz
    mov r15, rcx           # iters
    
    mov r10, [rbp+16]      # work
    
    # Calculate n = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14
    
    # Calculate ny*nz
    mov r11, r13
    imul r11, r14
    
    # Save on stack: [rsp+0]=b, [rsp+8]=x, [rsp+16]=n, [rsp+24]=work, [rsp+32]=ny*nz
    mov [rsp], r8
    mov [rsp+8], r9
    mov [rsp+16], rax
    mov [rsp+24], r10
    mov [rsp+32], r11
    
    # Setup pointers: rbx=r, rcx=p, rdx=q
    mov rbx, r10
    lea rcx, [r10 + rax*8]
    lea rdx, [r10 + rax*16]
    
    # First apply(x, q)
    xor r8, r8
.Li0:
    cmp r8, r12
    jge .Li0e
    
    xor r9, r9
.Lj0:
    cmp r9, r13
    jge .Lj0e
    
    xor r10, r10
.Lk0:
    cmp r10, r14
    jge .Lk0e
    
    # c = (i*ny + j)*nz + k
    mov rax, r8
    imul rax, r13
    add rax, r9
    imul rax, r14
    add rax, r10
    
    # s = 6 * x[c]
    mov r11, [rsp+8]
    movsd xmm0, [r11 + rax*8]
    mulsd xmm0, [rel const_6]
    
    # i > 0 check
    cmp r8, 0
    je .Limi0
    mov r11, [rsp+8]
    mov rsi, rax
    sub rsi, [rsp+32]
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limi0:
    
    # i < nx-1 check
    mov rsi, r12
    dec rsi
    cmp r8, rsi
    jge .Limi1
    mov r11, [rsp+8]
    mov rsi, rax
    add rsi, [rsp+32]
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limi1:
    
    # j > 0 check
    cmp r9, 0
    je .Limj0
    mov r11, [rsp+8]
    mov rsi, rax
    sub rsi, r14
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limj0:
    
    # j < ny-1 check
    mov rsi, r13
    dec rsi
    cmp r9, rsi
    jge .Limj1
    mov r11, [rsp+8]
    mov rsi, rax
    add rsi, r14
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limj1:
    
    # k > 0 check
    cmp r10, 0
    je .Limk0
    mov r11, [rsp+8]
    mov rsi, rax
    dec rsi
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limk0:
    
    # k < nz-1 check
    mov rsi, r14
    dec rsi
    cmp r10, rsi
    jge .Limk1
    mov r11, [rsp+8]
    mov rsi, rax
    inc rsi
    movsd xmm1, [r11 + rsi*8]
    subsd xmm0, xmm1
.Limk1:
    
    movsd [rdx + rax*8], xmm0
    
    inc r10
    jmp .Lk0
.Lk0e:
    inc r9
    jmp .Lj0
.Lj0e:
    inc r8
    jmp .Li0
.Li0e:
    
    # r = b - q; p = r
    xor rax, rax
.Linit:
    cmp rax, [rsp+16]
    jge .Linit_end
    
    mov r11, [rsp]
    mov r10, rdx
    movsd xmm0, [r11 + rax*8]
    movsd xmm1, [r10 + rax*8]
    subsd xmm0, xmm1
    
    movsd [rbx + rax*8], xmm0
    movsd [rcx + rax*8], xmm0
    
    inc rax
    jmp .Linit
.Linit_end:
    
    # rr = dot(r, r)
    pxor xmm0, xmm0
    xor rax, rax
.Ldotrr:
    cmp rax, [rsp+16]
    jge .Ldotrr_end
    movsd xmm1, [rbx + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .Ldotrr
.Ldotrr_end:
    movsd [rsp+40], xmm0
    
    # CG iteration loop
    xor r8, r8
.Lcg:
    cmp r8, r15
    jge .Lcg_end
    
    # apply(p, q)
    xor r9, r9
.Li1:
    cmp r9, r12
    jge .Li1e
    
    xor r10, r10
.Lj1:
    cmp r10, r13
    jge .Lj1e
    
    xor r11, r11
.Lk1:
    cmp r11, r14
    jge .Lk1e
    
    mov rax, r9
    imul rax, r13
    add rax, r10
    imul rax, r14
    add rax, r11
    
    movsd xmm0, [rcx + rax*8]
    mulsd xmm0, [rel const_6]
    
    cmp r9, 0
    je .Limi0_2
    mov rsi, rax
    sub rsi, [rsp+32]
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limi0_2:
    
    mov rsi, r12
    dec rsi
    cmp r9, rsi
    jge .Limi1_2
    mov rsi, rax
    add rsi, [rsp+32]
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limi1_2:
    
    cmp r10, 0
    je .Limj0_2
    mov rsi, rax
    sub rsi, r14
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limj0_2:
    
    mov rsi, r13
    dec rsi
    cmp r10, rsi
    jge .Limj1_2
    mov rsi, rax
    add rsi, r14
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limj1_2:
    
    cmp r11, 0
    je .Limk0_2
    mov rsi, rax
    dec rsi
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limk0_2:
    
    mov rsi, r14
    dec rsi
    cmp r11, rsi
    jge .Limk1_2
    mov rsi, rax
    inc rsi
    movsd xmm1, [rcx + rsi*8]
    subsd xmm0, xmm1
.Limk1_2:
    
    movsd [rdx + rax*8], xmm0
    
    inc r11
    jmp .Lk1
.Lk1e:
    inc r10
    jmp .Lj1
.Lj1e:
    inc r9
    jmp .Li1
.Li1e:
    
    # alpha = rr / dot(p, q)
    pxor xmm1, xmm1
    xor rax, rax
.Ldotpq:
    cmp rax, [rsp+16]
    jge .Ldotpq_end
    movsd xmm2, [rcx + rax*8]
    movsd xmm3, [rdx + rax*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    inc rax
    jmp .Ldotpq
.Ldotpq_end:
    
    movsd xmm0, [rsp+40]
    divsd xmm0, xmm1
    movsd [rsp+48], xmm0
    
    # x += alpha*p; r -= alpha*q
    xor rax, rax
.Lupd_xr:
    cmp rax, [rsp+16]
    jge .Lupd_xr_end
    
    movsd xmm0, [rsp+48]
    
    mov rsi, [rsp+8]
    movsd xmm1, [rcx + rax*8]
    movsd xmm2, [rsi + rax*8]
    movsd xmm3, xmm0
    mulsd xmm3, xmm1
    addsd xmm2, xmm3
    movsd [rsi + rax*8], xmm2
    
    movsd xmm1, [rdx + rax*8]
    movsd xmm2, [rbx + rax*8]
    movsd xmm3, xmm0
    mulsd xmm3, xmm1
    subsd xmm2, xmm3
    movsd [rbx + rax*8], xmm2
    
    inc rax
    jmp .Lupd_xr
.Lupd_xr_end:
    
    # rr_new = dot(r, r)
    pxor xmm1, xmm1
    xor rax, rax
.Ldotrr2:
    cmp rax, [rsp+16]
    jge .Ldotrr2_end
    movsd xmm2, [rbx + rax*8]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    inc rax
    jmp .Ldotrr2
.Ldotrr2_end:
    
    movsd xmm0, [rsp+40]
    divsd xmm1, xmm0
    movsd [rsp+48], xmm1
    movsd [rsp+40], xmm1
    
    # p = r + beta*p
    xor rax, rax
.Lupd_p:
    cmp rax, [rsp+16]
    jge .Lupd_p_end
    
    movsd xmm0, [rsp+48]
    movsd xmm1, [rcx + rax*8]
    movsd xmm2, [rbx + rax*8]
    
    movsd xmm3, xmm0
    mulsd xmm3, xmm1
    addsd xmm2, xmm3
    movsd [rcx + rax*8], xmm2
    
    inc rax
    jmp .Lupd_p
.Lupd_p_end:
    
    inc r8
    jmp .Lcg
.Lcg_end:
    
    movsd xmm0, [rsp+40]
    
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
