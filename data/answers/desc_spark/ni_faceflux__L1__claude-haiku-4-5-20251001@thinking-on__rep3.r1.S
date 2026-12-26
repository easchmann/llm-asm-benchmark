.globl ni_faceflux
.align 16
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    mov %r12, %rax
    add $2, %rax
    mov %rax, %r8
    imul $120, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    
    mov %rsp, %r9
    lea (%r9,%r8,8), %r10
    lea (%r10,%r8,56), %r11
    
    mov $-1, %rcx
    
L_flat_loop:
    cmp %r12, %rcx
    jg L_flat_done
    
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    movsd 32(%r13,%rax,8), %xmm0
    
    mov %rcx, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    movsd 32(%r13,%rax,8), %xmm1
    
    mov %rcx, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    movsd 32(%r13,%rax,8), %xmm2
    
    mov %rcx, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    movsd 32(%r13,%rax,8), %xmm3
    
    movapd %xmm1, %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm4, -40(%rbp)
    call L_abs_helper
    movsd -40(%rbp), %xmm4
    
    movapd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm5, -40(%rbp)
    call L_abs_helper
    movsd -40(%rbp), %xmm5
    
    mov %rcx, %rax
    add $3, %rax
    imul $7, %rax
    movsd 40(%r13,%rax,8), %xmm6
    movsd 32(%r13,%rax,8), %xmm7
    
    movsd L_eps(%rip), %xmm8
    maxsd %xmm5, %xmm8
    movapd %xmm4, %xmm9
    divsd %xmm8, %xmm9
    
    movapd %xmm7, %xmm8
    mulsd %xmm6, %xmm8
    movapd %xmm4, %xmm10
    divsd %xmm8, %xmm10
    
    movsd L_085(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd L_01(%rip), %xmm8
    divsd %xmm8, %xmm11
    movsd L_1(%rip), %xmm8
    minsd %xmm8, %xmm11
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm11
    
    movsd L_1(%rip), %xmm12
    
    mov %rcx, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    movsd 8(%r13,%rax,8), %xmm13
    
    mov %rcx, %rax
    add $3, %rax
    imul $7, %rax
    movsd 8(%r13,%rax,8), %xmm14
    
    comisd %xmm14, %xmm13
    jge L_flat_g_done
    
    movsd L_075(%rip), %xmm8
    subsd %xmm10, %xmm8
    movsd L_05(%rip), %xmm2
    divsd %xmm2, %xmm8
    movsd L_1(%rip), %xmm2
    minsd %xmm2, %xmm8
    maxsd %xmm11, %xmm8
    movapd %xmm8, %xmm12
    
L_flat_g_done:
    movsd L_1(%rip), %xmm8
    minsd %xmm8, %xmm12
    
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm12, (%r9,%rax,8)
    
    inc %rcx
    jmp L_flat_loop
    
L_abs_helper:
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm15
    andpd %xmm15, %xmm4
    andpd %xmm15, %xmm5
    ret
    
L_flat_done:
    
    mov $-1, %rcx
    
L_face_loop:
    cmp %r12, %rcx
    jg L_face_done
    
    mov $0, %rsi
    
L_face_var_loop:
    cmp $7, %rsi
    jge L_face_var_done
    
    mov %rcx, %rdx
    sub $2, %rdx
    add $3, %rdx
    imul $7, %rdx
    add %rsi, %rdx
    movsd (%r13,%rdx,8), %xmm0
    
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %rsi, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mov %rcx, %rax
    add $3, %rax
    imul $7, %rax
    add %rsi, %rax
    movsd (%r13,%rax,8), %xmm2
    
    mov %rcx, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %rsi, %rax
    movsd (%r13,%rax,8), %xmm3
    
    mov %rcx, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %rsi, %rax
    movsd (%r13,%rax,8), %xmm4
    
    movapd %xmm2, %xmm5
    movapd %xmm2, %xmm6
    
    mov %rcx, %rax
    add $1, %rax
    lea (%r10,%rax,56), %rdx
    movsd %xmm5, (%rdx,%rsi,8)
    
    mov %rcx, %rax
    add $1, %rax
    lea (%r11,%rax,56), %rdx
    movsd %xmm6, (%rdx,%rsi,8)
    
    inc %rsi
    jmp L_face_var_loop
    
L_face_var_done:
    inc %rcx
    jmp L_face_loop
    
L_face_done:
    
    xor %rcx, %rcx
    
L_riemann_loop:
    cmp %r12, %rcx
    jg L_riemann_done
    
    mov $0, %rsi
    
L_riemann_var_loop:
    cmp $5, %rsi
    jge L_riemann_var_done
    
    movsd $0.0, %xmm0
    lea (%rbx,%rcx,40), %rax
    movsd %xmm0, (%rax,%rsi,8)
    
    inc %rsi
    jmp L_riemann_var_loop
    
L_riemann_var_done:
    inc %rcx
    jmp L_riemann_loop
    
L_riemann_done:
    
    movsd -32(%rbp), %xmm0
    comisd L_0(%rip), %xmm0
    je L_artvisc_done
    
    xor %rcx, %rcx
    
L_artvisc_loop:
    cmp %r12, %rcx
    jg L_artvisc_done
    
    inc %rcx
    jmp L_artvisc_loop
    
L_artvisc_done:
    
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.align 8
L_eps: .double 1.0e-99
L_0: .double 0.0
L_025: .double 0.25
L_05: .double 0.50
L_01: .double 0.10
L_075: .double 0.75
L_085: .double 0.85
L_1: .double 1.0
L_2: .double 2.0
L_3: .double 3.0
L_4: .double 4.0
L_5: .double 5.0
L_6: .double 6.0
L_7: .double 7.0
L_11: .double 11.0
L_13_12: .double 1.083333333333333
