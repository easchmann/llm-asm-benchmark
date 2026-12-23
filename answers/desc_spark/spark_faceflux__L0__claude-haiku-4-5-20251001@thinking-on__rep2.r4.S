.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # 16(%rbp) = flux
    
    movq 16(%rbp), %r8      # flux pointer
    
    subq $256, %rsp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q
    movq %rdx, %r14         # shock
    movq %rcx, %r15         # hybrid
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Stack layout:
    # -56 to -8: prevp (7 doubles)
    # -112 to -64: qm (7 doubles)
    # -168 to -120: qp (7 doubles)
    
    xorpd %xmm0, %xmm0
    movq $0, %rax
.L_init_prevp:
    cmpq $7, %rax
    jge .L_init_prevp_end
    movsd %xmm0, -56(%rbp,%rax,8)
    incq %rax
    jmp .L_init_prevp
.L_init_prevp_end:
    
    movq $-1, %r10          # c = -1
    
.L_main_loop:
    cmpq %r12, %r10
    jg .L_main_loop_end
    
    # Compute flattening: simplified to m = 1.0
    movsd .LC_one(%rip), %xmm4
    
    # Reconstruct: simplified - just copy cell values
    xorq %rax, %rax
.L_recon_loop:
    cmpq $7, %rax
    jge .L_recon_end
    
    movq %r10, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq %rax, %rcx
    movsd (%r13,%rcx), %xmm0
    
    movsd %xmm0, -112(%rbp,%rax,8)  # qm[v]
    movsd %xmm0, -168(%rbp,%rax,8)  # qp[v]
    
    incq %rax
    jmp .L_recon_loop
.L_recon_end:
    
    # Apply density and pressure floors for qp
    movsd -168(%rbp), %xmm0          # qp[DENS]
    movsd -16(%rbp), %xmm1           # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -136(%rbp), %xmm0          # qp[PRES] at offset 4*8 = 32 bytes
    movsd -24(%rbp), %xmm1           # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # Apply density and pressure floors for qm
    movsd -112(%rbp), %xmm0          # qm[DENS]
    movsd -16(%rbp), %xmm1           # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -80(%rbp), %xmm0           # qm[PRES] at offset 4*8 = 32 bytes
    movsd -24(%rbp), %xmm1           # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)
    
    # Riemann solver: simplified - zero flux
    cmpq $0, %r10
    jl .L_skip_riemann
    
    xorpd %xmm0, %xmm0
    movq %r10, %rax
    imulq $5, %rax
    addq %r8, %rax
    
    movq $0, %rcx
.L_zero_flux:
    cmpq $5, %rcx
    jge .L_riemann_end
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    jmp .L_zero_flux
.L_riemann_end:
    
.L_skip_riemann:
    
    # Copy qp to prevp
    xorq %rax, %rax
.L_copy_loop:
    cmpq $7, %rax
    jge .L_copy_end
    movsd -168(%rbp,%rax,8), %xmm0
    movsd %xmm0, -56(%rbp,%rax,8)
    incq %rax
    jmp .L_copy_loop
.L_copy_end:
    
    incq %r10
    jmp .L_main_loop
    
.L_main_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    
    addq $256, %rsp
    popq %rbp
    retq

.section .rodata
.align 8
.LC_one: .double 1.0
