.globl spark_faceflux
.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15b          # r15b = hybrid (only need 1 byte)
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Local arrays on stack:
    # prevp at -88 (7 doubles = 56 bytes)
    # qm at -144 (7 doubles = 56 bytes)
    # qp at -200 (7 doubles = 56 bytes)
    # UL, UR, FL, FR for riemann at -280 (20 doubles = 160 bytes)
    
    mov $-1, %r10            # c = -1
    
.loop_start:
    cmp %r12, %r10
    jg .loop_end
    
    # Calculate f = flattening(q, c) - implement simplified version
    # For now, use f = 1.0 always (can be optimized later)
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    lea -144(%rbp), %r8      # qm address
    lea -200(%rbp), %r9      # qp address
    
    mov $0, %ecx             # v loop
    
.recon_loop:
    cmp $7, %ecx
    jge .recon_done
    
    # Get stencil values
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
    add $5, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm8
    
    # s4 = Q(c+2, v)
    mov %r10, %rax
    add $6, %rax
    imul $56, %rax
    mov %rcx, %rdx
    shl $3, %rdx
    add %rdx, %rax
    movsd (%r13, %rax), %xmm9
    
    # Simplified reconstruction: use s2 directly (no flattening/WENO)
    movsd %xmm7, %xmm10
    movsd %xmm7, %xmm11
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm10, (%r9, %rax)  # qp[v]
    movsd %xmm11, (%r8, %rax)  # qm[v]
    
    add $1, %ecx
    jmp .recon_loop
    
.recon_done:
    # Apply density/pressure floors
    movsd -16(%rbp), %xmm0  # smalldens
    movsd (%r8), %xmm1      # qm[DENS]
    comisd %xmm1, %xmm0
    jbe 1f
    movsd %xmm0, (%r8)
1:
    movsd -24(%rbp), %xmm0  # smallpres
    movsd 32(%r8), %xmm1    # qm[PRES] at offset 4*8
    comisd %xmm1, %xmm0
    jbe 1f
    movsd %xmm0, 32(%r8)
1:
    movsd -16(%rbp), %xmm0  # smalldens
    movsd (%r9), %xmm1      # qp[DENS]
    comisd %xmm1, %xmm0
    jbe 1f
    movsd %xmm0, (%r9)
1:
    movsd -24(%rbp), %xmm0  # smallpres
    movsd 32(%r9), %xmm1    # qp[PRES] at offset 4*8
    comisd %xmm1, %xmm0
    jbe 1f
    movsd %xmm0, 32(%r9)
1:
    
    # If c >= 0, call riemann and compute viscosity
    cmp $0, %r10
    jl .skip_riemann
    
    # Simplified riemann: set flux to zero
    mov %r10, %rax
    imul $40, %rax           # 5 doubles per face
    
    mov $0, %ecx
.riemann_zero:
    cmp $5, %ecx
    jge .riemann_done
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %rax)
    
    add $8, %rax
    add $1, %ecx
    jmp .riemann_zero
    
.riemann_done:
    
.skip_riemann:
    
    # Copy qp to prevp
    mov $0, %ecx
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm0
    movsd %xmm0, -88(%rbp, %rax)
    
    add $1, %ecx
    jmp .copy_loop
    
.copy_done:
    
    add $1, %r10
    jmp .loop_start
    
.loop_end:
    add $512, %rsp
    pop %rbp
    ret
