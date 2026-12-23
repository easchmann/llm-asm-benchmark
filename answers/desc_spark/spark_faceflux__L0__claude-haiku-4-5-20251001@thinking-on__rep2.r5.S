.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $288, %rsp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    
    movq %rdi, %rbx         # n
    movq %rsi, %r12         # q
    movq %rdx, %r13         # shock
    movq %rcx, %r14         # hybrid
    movq %r8, %r15          # flux
    
    # Save FP parameters on stack
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Stack layout for local arrays (growing downward):
    # -40 to -88: prevp[0..6]
    # -96 to -144: qm[0..6]
    # -160 to -208: qp[0..6]
    
    # Initialize prevp to zeros
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L_init_prevp:
    cmpq $7, %rax
    jge .L_init_prevp_done
    movsd %xmm0, -40(%rbp,%rax,8)
    incq %rax
    jmp .L_init_prevp
.L_init_prevp_done:
    
    movq $-1, %rcx          # c = -1
    
.L_main_loop:
    cmpq %rbx, %rcx
    jg .L_main_loop_done
    
    # Calculate index into q: cell_index = c + 4 (guard offset)
    movq %rcx, %rax
    addq $4, %rax           # c + 4
    imulq $7, %rax          # 7 doubles per cell
    
    # Simplified reconstruction: just copy cell values
    xorq %rdx, %rdx         # v = 0
.L_recon_loop:
    cmpq $7, %rdx
    jge .L_recon_done
    
    movsd (%r12,%rax,8), %xmm0
    movsd %xmm0, -96(%rbp,%rdx,8)   # qm[v]
    movsd %xmm0, -160(%rbp,%rdx,8)  # qp[v]
    
    addq $1, %rax
    incq %rdx
    jmp .L_recon_loop
    
.L_recon_done:
    
    # Apply density floor to qp[DENS]
    movsd -160(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Apply pressure floor to qp[PRES] (index 4)
    movsd -192(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    # Apply density floor to qm[DENS]
    movsd -96(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    # Apply pressure floor to qm[PRES] (index 4)
    movsd -128(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    # Process riemann if c >= 0
    cmpq $0, %rcx
    jl .L_skip_riemann
    
    # Zero flux for now
    movq %rcx, %rax
    imulq $5, %rax
    addq %r15, %rax
    
    xorpd %xmm0, %xmm0
    xorq %rdx, %rdx
.L_zero_flux_loop:
    cmpq $5, %rdx
    jge .L_zero_flux_done
    movsd %xmm0, (%rax,%rdx,8)
    incq %rdx
    jmp .L_zero_flux_loop
.L_zero_flux_done:
    
.L_skip_riemann:
    
    # Copy qp to prevp
    xorq %rax, %rax
.L_copy_loop:
    cmpq $7, %rax
    jge .L_copy_done
    movsd -160(%rbp,%rax,8), %xmm0
    movsd %xmm0, -40(%rbp,%rax,8)
    incq %rax
    jmp .L_copy_loop
.L_copy_done:
    
    incq %rcx
    jmp .L_main_loop
    
.L_main_loop_done:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    addq $288, %rsp
    popq %rbp
    retq
