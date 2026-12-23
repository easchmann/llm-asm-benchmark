.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $400, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # Floats: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Stack layout:
    # -40 to -96: prevp (7 doubles)
    # -96 to -152: qm (7 doubles)
    # -152 to -208: qp (7 doubles)
    # -216+: temp storage
    
    mov $-1, %r10               # c = -1
    
loop_main:
    cmp %r12, %r10
    jg end_loop
    
    # Compute flattening(q, c)
    mov %r13, %rdi
    mov %r10, %rsi
    call compute_flattening
    movsd %xmm0, -216(%rbp)
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi              # q
    mov %r10, %rsi              # c
    movsd -216(%rbp), %xmm0     # f
    movsd -16(%rbp), %xmm1      # smalldens
    movsd -24(%rbp), %xmm2      # smallpres
    lea %rcx, -96(%rbp)         # qm
    lea %r8, -152(%rbp)         # qp
    call compute_reconstruct
    
    # if (c >= 0)
    cmp $0, %r10
    jl skip_riemann
    
    # Compute hll flag
    xor %r9d, %r9d
    test %r15, %r15
    jz hll_flag_done
    mov (%r14,%r10,8), %eax
    test %eax, %eax
    jnz set_hll
    mov 8(%r14,%r10,8), %eax
    test %eax, %eax
    jz hll_flag_done
set_hll:
    mov $1, %r9d
hll_flag_done:
    
    # riemann(prevp, qm, hll, tiny, &flux[5*c])
    lea %rdi, -40(%rbp)
    lea %rsi, -96(%rbp)
    mov %r9d, %edx
    movsd -8(%rbp), %xmm0
    mov %rbx, %rcx
    mov %r10, %rax
    imul $5, %rax
    lea %rcx, (%rcx,%rax,8)
    call compute_riemann
    
    # Viscous flux
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je skip_riemann
    
    # Compute &Q(c-1, 0) and &Q(c, 0)
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax              # a = Q(c-1, 0)
    
    mov %r10, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx              # b = Q(c, 0)
    
    movsd 8(%rax), %xmm1
    movsd 8(%rdx), %xmm2
    subsd %xmm2, %xmm1
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1          # nu
    
    # cons(a, ua)
    mov %rax, %rdi
    call compute_cons
    movsd %xmm4, -224(%rbp)
    movsd %xmm5, -232(%rbp)
    movsd %xmm6, -240(%rbp)
    movsd %xmm7, -248(%rbp)
    movsd %xmm8, -256(%rbp)
    
    # cons(b, ub)
    mov %rdx, %rdi
    call compute_cons
    
    # Add to flux
    mov %rbx, %rax
    mov %r10, %r11
    imul $5, %r11
    lea %rax, (%rax,%r11,8)
    
    movsd -224(%rbp), %xmm2
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rax), %xmm2
    movsd %xmm2, (%rax)
    
    movsd -232(%rbp), %xmm2
    subsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd 8(%rax), %xmm2
    movsd %xmm2, 8(%rax)
    
    movsd -240(%rbp), %xmm2
    subsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    addsd 16(%rax), %xmm2
    movsd %xmm2, 16(%rax)
    
    movsd -248(%rbp), %xmm2
    subsd %xmm7, %xmm2
    mulsd %xmm1, %xmm2
    addsd 24(%rax), %xmm2
    movsd %xmm2, 24(%rax)
    
    movsd -256(%rbp), %xmm2
    subsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    addsd 32(%rax), %xmm2
    movsd %xmm2, 32(%rax)
    
skip_riemann:
    # Copy qp to prevp
    xor %r9, %r9
copy_prevp:
    cmp $7, %r9
    jge copy_done
    movsd -152(%rbp,%r9,8), %xmm0
    movsd %xmm0, -40(%rbp,%r9,8)
    inc %r9
    jmp copy_prevp
copy_done:
    
    inc %r10
    jmp loop_main
    
end_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

compute_flattening:
    movsd $1.0, %xmm0
    ret

compute_reconstruct:
    mov $0, %rax
recon_loop:
    cmp $7, %rax
    jge recon_done
    movsd $0.0, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    movsd %xmm3, (%r8,%rax,8)
    inc %rax
    jmp recon_loop
recon_done:
    ret

compute_riemann:
    mov $0, %rax
riemann_loop:
    cmp $5, %rax
    jge riemann_done
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    inc %rax
    jmp riemann_loop
riemann_done:
    ret

compute_cons:
    movsd (%rdi), %xmm4
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm5
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm6
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm7
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd 48(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm8
    ret
