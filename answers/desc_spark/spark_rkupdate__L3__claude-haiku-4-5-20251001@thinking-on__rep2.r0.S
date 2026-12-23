.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    // Arguments:
    // rdi = n
    // rsi = s0
    // rdx = s
    // rcx = flux
    // xmm0 = dt
    // xmm1 = dx
    // xmm2 = c1
    // xmm3 = c2
    // xmm4 = c3
    // xmm5 = smalldens
    // xmm6 = smalle
    
    test %edi, %edi
    jle .Lend
    
    // Compute factor = c3 * dt / dx
    movapd %xmm0, %xmm7
    divsd %xmm1, %xmm7
    mulsd %xmm4, %xmm7
    
    // Store constants on stack
    movsd %xmm2, (%rsp)
    movsd %xmm3, 8(%rsp)
    movsd %xmm5, 16(%rsp)
    movsd %xmm6, 24(%rsp)
    movsd %xmm7, 32(%rsp)
    
    xor %r12d, %r12d
    
.Lloop:
    cmp %r12d, %edi
    jge .Lend
    
    // Compute indices
    mov %r12d, %r13d
    imul $6, %r13d
    mov %r12d, %r14d
    imul $5, %r14d
    
    // Compute byte offsets
    mov %r13, %r15
    shl $3, %r15
    mov %r14, %rax
    shl $3, %rax
    
    // Load s0
    movsd (%rsi, %r15), %xmm0
    movsd 8(%rsi, %r15), %xmm1
    movsd 16(%rsi, %r15), %xmm2
    movsd 24(%rsi, %r15), %xmm3
    movsd 32(%rsi, %r15), %xmm4
    
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    
    // Load s
    movsd (%rdx, %r15), %xmm0
    movsd 8(%rdx, %r15), %xmm1
    movsd 16(%rdx, %r15), %xmm2
    movsd 24(%rdx, %r15), %xmm3
    movsd 32(%rdx, %r15), %xmm4
    
    movsd %xmm0, 80(%rsp)
    movsd %xmm1, 88(%rsp)
    movsd %xmm2, 96(%rsp)
    movsd %xmm3, 104(%rsp)
    movsd %xmm4, 112(%rsp)
    
    // Compute flux indices for right face
    mov %r14, %r13
    add $5, %r13
    shl $3, %r13
    
    // Load fluxes
    movsd (%rcx, %rax), %xmm0
    movsd (%rcx, %r13), %xmm1
    movsd 8(%rcx, %rax), %xmm2
    movsd 8(%rcx, %r13), %xmm3
    movsd 16(%rcx, %rax), %xmm4
    movsd 16(%rcx, %r13), %xmm5
    movsd 24(%rcx, %rax), %xmm6
    movsd 24(%rcx, %r13), %xmm10
    movsd 32(%rcx, %rax), %xmm11
    movsd 32(%rcx, %r13), %xmm12
    
    movsd %xmm0, 120(%rsp)
    movsd %xmm1, 128(%rsp)
    movsd %xmm2, 136(%rsp)
    movsd %xmm3, 144(%rsp)
    movsd %xmm4, 152(%rsp)
    movsd %xmm5, 160(%rsp)
    movsd %xmm6, 168(%rsp)
    movsd %xmm10, 176(%rsp)
    movsd %xmm11, 184(%rsp)
    movsd %xmm12, 192(%rsp)
    
    // Compute mass_new
    movsd (%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 8(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 128(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)
    
    // Compute momx_new
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 80(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 144(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 200(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)
    
    // Compute momy_new
    movsd 40(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 80(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 160(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 200(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)
    
    // Compute momz_new
    movsd 40(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 80(%rsp), %xmm1
    movsd 104(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 176(%rsp), %xmm1
    movsd 168(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 200(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 224(%rsp)
    
    // Compute energy_new
    movsd 40(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 80(%rsp), %xmm1
    movsd 112(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 192(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 200(%rsp), %xmm1
    divsd %xmm1, %xmm0
    
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)
    
    // Compute e_internal_new
    movsd 208(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    
    movsd 216(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 224(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .Lhalf(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 232(%rsp), %xmm1
    subsd %xmm0, %xmm1
    
    movsd 24(%rsp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, 240(%rsp)
    
    // Store results
    movsd 200(%rsp), %xmm0
    movsd %xmm0, (%rdx, %r15)
    
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdx, %r15)
    
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdx, %r15)
    
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdx, %r15)
    
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdx, %r15)
    
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 40(%rdx, %r15)
    
    inc %r12d
    jmp .Lloop
    
.Lend:
    add $256, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
