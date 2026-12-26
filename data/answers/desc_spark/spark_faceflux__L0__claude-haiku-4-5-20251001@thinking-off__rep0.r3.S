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
    
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
    sub $2000, %rsp  # Space for local arrays: prevp(56), qm(56), qp(56), L(56), R(56), F(40), etc.
    
    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = q
    mov %rdx, %r14   # r14 = shock
    mov %rcx, %r15   # r15 = hybrid
    mov %r8, %rbx    # rbx = flux (r8 is 8th argument passed in stack or via rcx)
    
    # Retrieve 8th argument (flux) from stack if needed
    mov 16(%rbp), %rbx  # flux pointer
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    lea -88(%rbp), %rax      # prevp at -88
    lea -144(%rbp), %r8      # qm at -144
    lea -200(%rbp), %r9      # qp at -200
    
    mov $-1, %r10            # c = -1
    
.loop_start:
    cmp %r12, %r10
    jg .loop_end
    
    # compute flattening factor f = 1.0 (simplified)
    movsd $1.0, %xmm4       # f = 1.0
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    # For each v from 0 to 6:
    mov $0, %ecx
.recon_loop:
    cmp $7, %ecx
    jge .recon_done
    
    # Get stencil values: s0=Q(c-2,v), s1=Q(c-1,v), s2=Q(c,v), s3=Q(c+1,v), s4=Q(c+2,v)
    # Q(i, v) = q[7*(i+4)+v], so offset is 7*8*(i+4) + 8*v
    
    mov %r10, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax          # 7*8
    add %rcx, %rax
    shl $3, %rax            # multiply component by 8
    movsd (%r13, %rax), %xmm5    # s0
    
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm6    # s1
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm7    # s2
    
    mov %r10, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm8    # s3
    
    mov %r10, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm9    # s4
    
    # Do WENO reconstruction (simplified - just use s2 for now)
    movsd %xmm7, %xmm10     # up = s2
    movsd %xmm7, %xmm11     # um = s2
    
    mov %ecx, %eax
    shl $3, %eax
    movsd %xmm10, -144(%rbp, %rax)  # qm[v]
    movsd %xmm11, -200(%rbp, %rax)  # qp[v]
    
    add $1, %ecx
    jmp .recon_loop
    
.recon_done:
    # Apply density/pressure floors
    movsd -16(%rbp), %xmm0  # smalldens
    movsd -144(%rbp), %xmm1 # qm[DENS]
    comisd %xmm1, %xmm0
    jbe .skip_qm_dens_floor
    movsd %xmm0, -144(%rbp)
.skip_qm_dens_floor:
    
    movsd -24(%rbp), %xmm0  # smallpres
    movsd -144(%rbp, 32, 1), %xmm1 # qm[PRES] at offset 4*8
    comisd %xmm1, %xmm0
    jbe .skip_qm_pres_floor
    movsd %xmm0, -144(%rbp, 32, 1)
.skip_qm_pres_floor:
    
    movsd -16(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .skip_qp_dens_floor
    movsd %xmm0, -200(%rbp)
.skip_qp_dens_floor:
    
    movsd -24(%rbp), %xmm0
    movsd -200(%rbp, 32, 1), %xmm1
    comisd %xmm1, %xmm0
    jbe .skip_qp_pres_floor
    movsd %xmm0, -200(%rbp, 32, 1)
.skip_qp_pres_floor:
    
    # If c >= 0, call riemann
    cmp $0, %r10
    jl .skip_riemann
    
    # Get Q(c-1, 0) into L at -256(%rbp)
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13, %rax), %rsi
    
    # Get Q(c, 0) into R at -312(%rbp)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13, %rax), %rdi
    
    # Call riemann - simplified: set F to zero
    mov %r10, %rax
    imul $40, %rax
    mov $0, %ecx
.riemann_loop:
    cmp $5, %ecx
    jge .riemann_done
    movsd $0.0, (%rbx, %rax)
    add $8, %rax
    add $1, %ecx
    jmp .riemann_loop
    
.riemann_done:
    
.skip_riemann:
    
    # Copy qp to prevp
    mov $0, %ecx
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    mov %ecx, %eax
    shl $3, %eax
    movsd -200(%rbp, %rax), %xmm0
    movsd %xmm0, -88(%rbp, %rax)
    add $1, %ecx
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
