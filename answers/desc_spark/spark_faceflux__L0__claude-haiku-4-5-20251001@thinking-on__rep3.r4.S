.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q
    movq %rdx, %r14         # shock
    movq %rcx, %r15         # hybrid
    movq %r8, %rbx          # flux
    
    # Store floating point parameters on stack
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    movq $-1, %r10          # c = -1
    
.loop_c:
    cmpq %r12, %r10
    jg .end_loop_c
    
    # Initialize flattening to 1.0
    movsd .one(%rip), %xmm4
    
    # Loop ii from c-1 to c+1
    movq %r10, %r9
    subq $1, %r9
    
.loop_ii:
    cmpq %r10, %r9
    jg .done_flatten
    addq $2, %r9
    cmpq %r10, %r9
    jg .done_flatten_inner
    
    # Q(ii+1, PRES) - Q(ii-1, PRES)
    movq %r9, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm0
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm1
    subsd %xmm1, %xmm0
    
    # Q(ii+2, PRES) - Q(ii-2, PRES)
    movq %r9, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm2
    
    movq %r9, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm3
    subsd %xmm3, %xmm2
    
    # Compute |dp| in xmm0
    movsd %xmm0, %xmm5
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    jae .dp_positive
    mulsd .neg_one(%rip), %xmm0
.dp_positive:
    
    # Compute |dp2| in xmm2
    movsd %xmm2, %xmm5
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    jae .dp2_positive
    mulsd .neg_one(%rip), %xmm2
.dp2_positive:
    
    # beta = ad / max(ad2, 1e-99)
    movsd .tiny_threshold(%rip), %xmm1
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, %xmm1
    
    # z = ad / (gamma * pressure)
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm2
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $40, %rax
    movsd (%r13,%rax), %xmm3
    mulsd %xmm3, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, %xmm6
    
    # f = (0.85 - beta) / 0.1
    movsd .float_085(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd .float_01(%rip), %xmm3
    divsd %xmm3, %xmm2
    
    # f = max(0, min(f, 1))
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .one(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    # Check velocity condition: Q(ii+1, VELX) < Q(ii-1, VELX)
    movq %r9, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13,%rax), %xmm3
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13,%rax), %xmm5
    
    ucomisd %xmm5, %xmm3
    jae .vel_not_decreasing
    
    # Velocity is decreasing: fz = (0.75 - z) / 0.5
    movsd .float_075(%rip), %xmm3
    subsd %xmm6, %xmm3
    movsd .float_05(%rip), %xmm5
    divsd %xmm5, %xmm3
    movsd .one(%rip), %xmm5
    minsd %xmm5, %xmm3
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm3
    maxsd %xmm3, %xmm2
    jmp .flatten_cont
    
.vel_not_decreasing:
    movsd .one(%rip), %xmm2
    
.flatten_cont:
    minsd %xmm2, %xmm4
    
.done_flatten_inner:
    movq %r10, %r9
    subq $1, %r9
    jmp .loop_ii
    
.done_flatten:
    
    # Reconstruct all 7 variables
    xorl %ecx, %ecx
    
.loop_v:
    cmpl $7, %ecx
    jge .done_reconstruct
    
    # Compute offset for variable v: v * 8
    movq %rcx, %r8
    imulq $8, %r8
    
    # Get stencil values s0 = Q(i-2, v)
    movq %r10, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r8, %rax
    movsd (%r13,%rax), %xmm0
    
    # s1 = Q(i-1, v)
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r8, %rax
    movsd (%r13,%rax), %xmm1
    
    # s2 = Q(i, v)
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r8, %rax
    movsd (%r13,%rax), %xmm2
    
    # s3 = Q(i+1, v)
    movq %r10, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r8, %rax
    movsd (%r13,%rax), %xmm3
    
    # s4 = Q(i+2, v)
    movq %r10, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r8, %rax
    movsd (%r13,%rax), %xmm5
    
    # Simplified reconstruction - just use s2 (no flattening applied)
    # Store qp and qm in stack space at offsets 256 and 384
    movsd %xmm2, 256(%rsp,%r8)  # qp[v] = s2
    movsd %xmm2, 384(%rsp,%r8)  # qm[v] = s2
    
    incl %ecx
    jmp .loop_v
    
.done_reconstruct:
    
    # Apply density and pressure floors
    # qp[DENS] = max(qp[DENS], smalldens)
    movsd 256(%rsp), %xmm0       # qp[0] (DENS)
    movsd -16(%rbp), %xmm1       # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, 256(%rsp)
    
    # qp[PRES] = max(qp[PRES], smallpres)  (PRES is at index 4, offset 32)
    movsd 288(%rsp), %xmm0       # qp[4] (PRES) = 256 + 32
    movsd -24(%rbp), %xmm1       # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)
    
    # qm[DENS] = max(qm[DENS], smalldens)
    movsd 384(%rsp), %xmm0       # qm[0] (DENS)
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)
    
    # qm[PRES] = max(qm[PRES], smallpres)
    movsd 416(%rsp), %xmm0       # qm[4] (PRES) = 384 + 32
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 416(%rsp)
    
    cmpq $0, %r10
    jl .skip_riemann
    
    # Basic flux computation (simplified - just zero for now)
    movq %r10, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.skip_riemann:
    
    incq %r10
    jmp .loop_c
    
.end_loop_c:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.one:              .double 1.0
.neg_one:          .double -1.0
.tiny_threshold:   .double 1e-99
.float_085:        .double 0.85
.float_075:        .double 0.75
.float_01:         .double 0.1
.float_05:         .double 0.5
