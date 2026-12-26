    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Save callee-saved registers
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    
    subq   $160, %rsp
    
    # Store constants
    movsd  %xmm0, 0(%rsp)      # dt
    movsd  %xmm1, 8(%rsp)      # dx
    movsd  %xmm2, 16(%rsp)     # c1
    movsd  %xmm3, 24(%rsp)     # c2
    movsd  %xmm4, 32(%rsp)     # c3
    movsd  %xmm5, 40(%rsp)     # smalldens
    movsd  %xmm6, 48(%rsp)     # smalle
    
    # Compute dt/dx
    movsd  0(%rsp), %xmm0
    divsd  8(%rsp), %xmm0
    movsd  %xmm0, 56(%rsp)
    
    # 0.5 constant
    movsd  .Lhalf(%rip), %xmm0
    movsd  %xmm0, 64(%rsp)
    
    # Loop counter
    xor    %r8, %r8             # i = 0
    
.Lloop:
    cmp    %rdi, %r8
    jae    .Ldone
    
    # Cell offset = i*48
    mov    %r8, %r9
    imul   $48, %r9, %r9
    # Face offset for flux[i] = i*40
    mov    %r8, %r10
    imul   $40, %r10, %r10
    
    # Pointers (avoid clobbering rbx, r12 as callee-saved)
    lea    (%rsi,%r9), %rax      # s0 cell
    lea    (%rdx,%r9), %rbp      # s cell
    lea    (%rcx,%r10), %r12     # flux[i]
    lea    40(%r12), %r13        # flux[i+1]
    
    # Load s0 values
    movsd  (%rax), %xmm0        # rho0
    movsd  8(%rax), %xmm1       # vx0
    movsd  16(%rax), %xmm2      # vy0
    movsd  24(%rax), %xmm3      # vz0
    movsd  32(%rax), %xmm4      # E0
    
    # Load s values
    movsd  (%rbp), %xmm5        # rho
    movsd  8(%rbp), %xmm6       # vx
    movsd  16(%rbp), %xmm7      # vy
    movsd  24(%rbp), %xmm8      # vz
    movsd  32(%rbp), %xmm9      # E
    
    # Compute U0 (store on stack)
    movsd  %xmm0, 96(%rsp)
    movapd %xmm0, %xmm10
    mulsd  %xmm1, %xmm10
    movsd  %xmm10, 104(%rsp)
    movapd %xmm0, %xmm10
    mulsd  %xmm2, %xmm10
    movsd  %xmm10, 112(%rsp)
    movapd %xmm0, %xmm10
    mulsd  %xmm3, %xmm10
    movsd  %xmm10, 120(%rsp)
    movapd %xmm0, %xmm10
    mulsd  %xmm4, %xmm10
    movsd  %xmm10, 128(%rsp)
    
    # Compute Us and keep in registers
    movsd  %xmm5, 136(%rsp)
    movapd %xmm5, %xmm10
    mulsd  %xmm6, %xmm10
    movsd  %xmm10, 144(%rsp)
    movapd %xmm5, %xmm10
    mulsd  %xmm7, %xmm10
    movapd %xmm10, %xmm14       # Us[2]
    movapd %xmm5, %xmm10
    mulsd  %xmm8, %xmm10
    movapd %xmm10, %xmm15       # Us[3]
    movapd %xmm5, %xmm10
    mulsd  %xmm9, %xmm10
    movapd %xmm10, %xmm11       # Us[4]
    
    # W[0]
    movsd  96(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movsd  136(%rsp), %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%r13), %xmm1
    movsd  (%r12), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm12        # W[0]
    
    # W[1]
    movsd  104(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movsd  144(%rsp), %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%r13), %xmm1
    movsd  8(%r12), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm13        # W[1]
    
    # W[2]
    movsd  112(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm14, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r13), %xmm1
    movsd  16(%r12), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movapd %xmm0, %xmm10        # W[2]
    
    # W[3]
    movsd  120(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm15, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%r13), %xmm1
    movsd  24(%r12), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movapd %xmm0, %xmm9         # W[3]
    
    # W[4]
    movsd  128(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm11, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  32(%r13), %xmm1
    movsd  32(%r12), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movapd %xmm0, %xmm8         # W[4]
    
    # rho' = max(W[0], smalldens)
    maxsd  40(%rsp), %xmm12
    movapd %xmm12, %xmm7        # rho'
    
    # vx'
    movapd %xmm13, %xmm6
    divsd  %xmm7, %xmm6
    
    # vy'
    movapd %xmm10, %xmm5
    divsd  %xmm7, %xmm5
    
    # vz'
    movapd %xmm9, %xmm4
    divsd  %xmm7, %xmm4
    
    # E' = max(W[4]/rho', smalle)
    movapd %xmm8, %xmm3
    divsd  %xmm7, %xmm3
    maxsd  48(%rsp), %xmm3
    
    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movapd %xmm6, %xmm0
    mulsd  %xmm6, %xmm0
    movapd %xmm5, %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm4, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  64(%rsp), %xmm0
    movapd %xmm3, %xmm1
    subsd  %xmm0, %xmm1
    maxsd  48(%rsp), %xmm1
    
    # Write back
    movsd  %xmm7, (%rbp)
    movsd  %xmm6, 8(%rbp)
    movsd  %xmm5, 16(%rbp)
    movsd  %xmm4, 24(%rbp)
    movsd  %xmm3, 32(%rbp)
    movsd  %xmm1, 40(%rbp)
    
    inc    %r8
    jmp    .Lloop
    
.Ldone:
    addq   $160, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
.Lhalf: .double 0.5
