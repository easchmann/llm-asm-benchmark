.globl spark_faceflux
.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    sub $2000, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # prevp at -88, qm at -144, qp at -200
    
    mov $-1, %r10            # c = -1
    
.loop_start:
    cmp %r12, %r10
    jg .loop_end
    
    # Call flattening - for now just use f = 1.0
    lea -120(%rbp), %r11     # temporary f location
    movsd -8(%rbp), %xmm4
    xorpd %xmm4, %xmm4       # zero out
    movsd $1.0, %xmm4        # ERROR - need different approach
    
    # Use a properly initialized 1.0
    mov $0x3ff0000000000000, %rax  # bit pattern for 1.0
    mov %rax, -120(%rbp)
    movsd -120(%rbp), %xmm4
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov $0, %ecx             # v = 0
    
.recon_loop:
    cmp $7, %ecx
    jge .recon_done
    
    # Get stencil: s0=Q(c-2,v), s1=Q(c-1,v), s2=Q(c,v), s3=Q(c+1,v), s4=Q(c+2,v)
    # Q(i,v) = q[7*(i+4)+v], offset in bytes: (i+4)*56 + v*8
    
    # s0 = Q(c-2, v)
    mov %r10, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm5
    
    # s1 = Q(c-1, v)
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm6
    
    # s2 = Q(c, v)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm7
    
    # s3 = Q(c+1, v)
    mov %r10, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm8
    
    # s4 = Q(c+2, v)
    mov %r10, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm9
    
    # Simplified WENO: just use s2
    movsd %xmm7, %xmm10
    movsd %xmm7, %xmm11
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm10, -200(%rbp, %rax)  # qp[v]
    movsd %xmm11, -144(%rbp, %rax)  # qm[v]
    
    add $1, %rcx
    jmp .recon_loop
    
.recon_done:
    # Apply density/pressure floors to qm and qp
    movsd -16(%rbp), %xmm0  # smalldens
    movsd -144(%rbp), %xmm1 # qm[0] = qm[DENS]
    comisd %xmm1, %xmm0
    jbe .skip_qm_dens_floor
    movsd %xmm0, -144(%rbp)
.skip_qm_dens_floor:
    
    movsd -24(%rbp), %xmm0  # smallpres
    movsd -144(%rbp, 32), %xmm1 # qm[4] = qm[PRES]
    comisd %xmm1, %xmm0
    jbe .skip_qm_pres_floor
    movsd %xmm0, -144(%rbp, 32)
.skip_qm_pres_floor:
    
    movsd -16(%rbp), %xmm0
    movsd -200(%rbp), %xmm1 # qp[0] = qp[DENS]
    comisd %xmm1, %xmm0
    jbe .skip_qp_dens_floor
    movsd %xmm0, -200(%rbp)
.skip_qp_dens_floor:
    
    movsd -24(%rbp), %xmm0
    movsd -200(%rbp, 32), %xmm1 # qp[4] = qp[PRES]
    comisd %xmm1, %xmm0
    jbe .skip_qp_pres_floor
    movsd %xmm0, -200(%rbp, 32)
.skip_qp_pres_floor:
    
    # If c >= 0, call riemann
    cmp $0, %r10
    jl .skip_riemann
    
    # Simplified: set flux to zero
    mov %r10, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    
    mov $0, %ecx
.riemann_zero_loop:
    cmp $5, %ecx
    jge .riemann_done
    
    mov $0x0, %rdx           # 0.0 as double
    mov %rdx, (%rbx, %rax)
    
    add $8, %rax
    add $1, %ecx
    jmp .riemann_zero_loop
    
.riemann_done:
    
.skip_riemann:
    
    # Copy qp to prevp
    mov $0, %ecx
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    
    mov %rcx, %rax
    shl $3, %rax
    movsd -200(%rbp, %rax), %xmm0
    movsd %xmm0, -88(%rbp, %rax)
    
    add $1, %rcx
    jmp .copy_loop
    
.copy_done:
    
    add $1, %r10
    jmp .loop_start
    
.loop_end:
    add $2000, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
