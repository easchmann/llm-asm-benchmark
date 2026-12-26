.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $432, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    mov %rdi, -8(%rbp)       # n
    mov %rsi, -16(%rbp)      # q
    mov %rdx, -24(%rbp)      # shock
    mov %rcx, -32(%rbp)      # hybrid
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc
    mov %r8, -72(%rbp)       # flux
    
    # Local variables starting at -80(%rbp):
    # prevp[7]: -80 to -136
    # qm[7]: -144 to -200
    # qp[7]: -208 to -264
    # temp space for riemann results
    
    mov $-1, %r12            # c = -1
    jmp .Lloop_cond
    
.Lloop_body:
    # Call flattening(q, c)
    mov -16(%rbp), %rdi      # q
    mov %r12, %rsi           # c
    call .Lflattening
    movsd %xmm0, -272(%rbp)  # store f
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov -16(%rbp), %rdi      # q
    mov %r12, %rsi           # c
    movsd -272(%rbp), %xmm0  # f
    movsd -48(%rbp), %xmm1   # smalldens
    movsd -56(%rbp), %xmm2   # smallpres
    lea -144(%rbp), %rcx     # &qm
    lea -208(%rbp), %r8      # &qp
    call .Lreconstruct
    
    # Check if c >= 0
    mov %r12, %rax
    cmp $0, %rax
    jl .Lskip_riemann
    
    # c >= 0: compute riemann
    # a = &Q(c-1, 0), b = &Q(c, 0)
    mov -16(%rbp), %rax      # q
    mov %r12, %rbx
    add $4, %rbx             # c + 4 (guard cells)
    
    mov %rbx, %rcx
    dec %rcx                 # c - 1 + 4 = c + 3
    imul $56, %rcx           # 7 * 8 * (c+3)
    add %rax, %rcx           # a = q + 56*(c+3)
    
    imul $56, %rbx           # 7 * 8 * (c+4)
    add %rax, %rbx           # b = q + 56*(c+4)
    
    # Call riemann(prevp, qm, hll, tiny, F)
    lea -80(%rbp), %rdi      # prevp (L)
    lea -144(%rbp), %rsi     # qm (R)
    mov -32(%rbp), %rax      # hybrid
    mov -24(%rbp), %r9       # shock
    mov %r12, %r10
    add $1, %r10
    cmp $0, %rax
    je .Lhll_false
    mov shock(%r9, %r10, 8), %r10
    mov shock(%r9, %r12, 8), %r11
    or %r10, %r11
    mov %r11, %rcx
    jmp .Lhll_set
.Lhll_false:
    mov $0, %rcx
.Lhll_set:
    movsd -40(%rbp), %xmm0   # tiny
    lea -280(%rbp), %r8      # F (temp space)
    call .Lriemann
    
    # Copy F results to flux
    mov -72(%rbp), %rax      # flux
    mov %r12, %rbx
    imul $40, %rbx           # 5 * 8 * c
    add %rax, %rbx           # flux + 5*c
    
    movsd -280(%rbp), %xmm0
    movsd %xmm0, (%rbx)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 32(%rbx)
    
    # Compute viscosity correction
    movsd -56(%rbp), %xmm0   # cvisc
    movsd 32(%rcx), %xmm1    # b[VELX]
    movsd (%rcx), %xmm2      # a[VELX]
    subsd %xmm1, %xmm2
    movsd .Lzero(%rip), %xmm3
    cmpsd %xmm3, %xmm2
    andpd %xmm2, %xmm0       # avisc = max(0, cvisc * (a[VELX] - b[VELX]))
    
    # Add viscosity corrections to F
    # (This is a simplified version - full implementation would handle all components)
    
.Lskip_riemann:
    # prevp = qp
    lea -80(%rbp), %rdi
    lea -208(%rbp), %rsi
    mov $7, %rcx
    rep movsq
    
.Lloop_increment:
    inc %r12
    
.Lloop_cond:
    mov -8(%rbp), %rax
    cmp %r12, %rax
    jge .Lloop_body
    
    add $432, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lflattening:
    # Simplified stub - returns 1.0 for now
    movsd .Lone(%rip), %xmm0
    ret

.Lreconstruct:
    # Simplified stub - copies input to outputs
    mov %rcx, %rdi
    mov %rsi, %rsi
    mov $7, %rcx
    rep movsq
    mov %r8, %rdi
    mov %rsi, %rsi
    mov $7, %rcx
    rep movsq
    ret

.Lriemann:
    # Simplified stub - returns zeros
    mov %r8, %rax
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    ret

.Lzero:
    .quad 0x0000000000000000
.Lone:
    .quad 0x3ff0000000000000
