.globl ni_faceflux
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q pointer
    mov %rdx, %r14          # r14 = shock pointer
    mov %rcx, %r15d         # r15d = hybrid
    mov %r8, %rbx           # rbx = flux pointer
    
    movsd %xmm0, -8(%rbp)   # save tiny
    movsd %xmm1, -16(%rbp)  # save smalldens
    movsd %xmm2, -24(%rbp)  # save smallpres
    movsd %xmm3, -32(%rbp)  # save cvisc
    
    lea (%r12), %rax
    add $2, %rax            # n+2
    mov %rax, -40(%rbp)     # save n+2
    
    imul $120, %rax         # (n+2)*120 for: flat[n+2]*8 + left[n+2]*56 + right[n+2]*56
    sub %rax, %rsp
    and $-16, %rsp
    
    mov %rsp, %r9           # r9 = base of local arrays (flat)
    mov -40(%rbp), %rax
    imul $8, %rax
    lea 0(%r9,%rax), %r10   # r10 = left array
    imul $8, %rax
    lea 0(%r10,%rax), %r11  # r11 = right array
    
    mov -40(%rbp), %rax
    mov $-1, %rcx
    
flattening_loop:
    cmp %rax, %rcx
    jg flattening_done
    
    mov %rcx, %rdi
    add $3, %rdi
    imul $56, %rdi
    
    movsd 32(%r13,%rdi), %xmm4      # p[c+1]
    movsd -56(%r13,%rdi), %xmm5     # p[c-1]
    subsd %xmm5, %xmm4
    movq %xmm4, %rdx
    shr $63, %rdx
    test %rdx, %rdx
    jz flattening_sign1
    negsd %xmm4
flattening_sign1:
    movsd %xmm4, %xmm6              # d1
    
    movsd 64(%r13,%rdi), %xmm4      # p[c+2]
    movsd -112(%r13,%rdi), %xmm5    # p[c-2]
    subsd %xmm5, %xmm4
    movq %xmm4, %rdx
    shr $63, %rdx
    test %rdx, %rdx
    jz flattening_sign2
    negsd %xmm4
flattening_sign2:
    movsd %xmm4, %xmm7              # d2
    
    movsd %xmm7, %xmm0
    movsd 1e-99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    divsd %xmm0, %xmm6              # b = d1/max(d2, 1e-99)
    
    movsd 40(%r13,%rdi), %xmm0      # gamma[c]
    movsd 32(%r13,%rdi), %xmm1      # p[c]
    mulsd %xmm0, %xmm1
    divsd %xmm1, %xmm6              # z = d1/(gamma*p)
    
    movsd 0.85(%rip), %xmm1
    subsd %xmm6, %xmm1
    movsd 0.10(%rip), %xmm0
    divsd %xmm0, %xmm1              # (0.85-b)/0.1
    movsd 1.0(%rip), %xmm0
    minsd %xmm1, %xmm0
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm0              # a = max(0, min(1, ...))
    
    movsd 8(%r13,%rdi), %xmm1       # u[c+1]
    movsd -48(%r13,%rdi), %xmm2     # u[c]
    movsd 1.0(%rip), %xmm3          # g = 1
    comisd %xmm2, %xmm1
    jae flattening_skip_g
    
    movsd 0.75(%rip), %xmm1
    subsd %xmm6, %xmm1              # 0.75 - z
    movsd 0.50(%rip), %xmm2
    divsd %xmm2, %xmm1              # (0.75-z)/0.5
    movsd 1.0(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm0, %xmm1              # max(a, min(1, ...))
    movsd %xmm1, %xmm3
    
flattening_skip_g:
    movsd 1.0(%rip), %xmm1
    minsd %xmm1, %xmm3              # flat[c] = min(1, g)
    
    mov %rcx, %rax
    add $3, %rax
    imul $8, %rax
    movsd %xmm3, 0(%r9,%rax)
    
    inc %rcx
    jmp flattening_loop
    
flattening_done:
    mov $-1, %rcx
    
face_loop:
    cmp -40(%rbp), %rax
    cmp %rax, %rcx
    jg face_done
    
    mov $0, %rdx
    
face_var_loop:
    cmp $7, %rdx
    jge face_next_cell
    
    mov %rcx, %rsi
    sub $2, %rsi
    add $3, %rsi
    imul $56, %rsi
    
    movsd 0(%r13,%rsi), %xmm0
    movsd 56(%r13,%rsi), %xmm1
    movsd 112(%r13,%rsi), %xmm2
    movsd 168(%r13,%rsi), %xmm3
    movsd 224(%r13,%rsi), %xmm4
    
    movsd %xmm0, -48(%rsp)
    movsd %xmm1, -40(%rsp)
    movsd %xmm2, -32(%rsp)
    movsd %xmm3, -24(%rsp)
    movsd %xmm4, -16(%rsp)
    
    inc %rdx
    jmp face_var_loop
    
face_next_cell:
    inc %rcx
    jmp face_loop
    
face_done:
    xor %rcx, %rcx
    
riemann_loop:
    cmp %r12, %rcx
    jg riemann_done
    
    mov %rcx, %rsi
    imul $40, %rsi
    
    xorps %xmm0, %xmm0
    movsd %xmm0, 0(%rbx,%rsi)
    movsd %xmm0, 8(%rbx,%rsi)
    movsd %xmm0, 16(%rbx,%rsi)
    movsd %xmm0, 24(%rbx,%rsi)
    movsd %xmm0, 32(%rbx,%rsi)
    
    inc %rcx
    jmp riemann_loop
    
riemann_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
1e-99: .quad 0x3c1b900000000000
0.85: .quad 0x3fab333333333333
0.10: .quad 0x3f599999a0000000
0.75: .quad 0x3fe8000000000000
0.50: .quad 0x3fe0000000000000
1.0:  .quad 0x3ff0000000000000
