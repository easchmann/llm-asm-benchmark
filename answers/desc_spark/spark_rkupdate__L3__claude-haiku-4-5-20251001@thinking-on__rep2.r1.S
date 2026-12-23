.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    test %edi, %edi
    jle .Lend
    
    // Compute factor = c3 * dt / dx
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7
    mulsd %xmm4, %xmm7
    
    // Store constants on stack
    movsd %xmm2, (%rsp)
    movsd %xmm3, 8(%rsp)
    movsd %xmm5, 16(%rsp)
    movsd %xmm6, 24(%rsp)
    movsd %xmm7, 32(%rsp)
    
    xor %r8, %r8
    
.Lloop:
    cmp %r8, %rdi
    jge .Lend
    
    mov %r8, %r9
    imul $6, %r9
    
    mov %r8, %r10
    imul $5, %r10
    
    // Load s0
    movsd (%rsi, %r9, 8), %xmm0
    movsd 8(%rsi, %r9, 8), %xmm1
    movsd 16(%rsi, %r9, 8), %xmm2
    movsd 24(%rsi, %r9, 8), %xmm3
    movsd 32(%rsi, %r9, 8), %xmm4
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    
    // Load s
    movsd (%rdx, %r9, 8), %xmm0
    movsd 8(%rdx, %r9, 8), %xmm1
    movsd 16(%rdx, %r9, 8), %xmm2
    movsd 24(%rdx, %r9, 8), %xmm3
    movsd 32(%rdx, %r9, 8), %xmm4
    movsd %xmm0, 80(%rsp)
    movsd %xmm1, 88(%rsp)
    movsd %xmm2, 96(%rsp)
    movsd %xmm3, 104(%rsp)
    movsd %xmm4, 112(%rsp)
    
    // Load flux left
    movsd (%rcx, %r10, 8), %xmm0
    movsd 8(%rcx, %r10, 8), %xmm1
    movsd 16(%rcx, %r10, 8), %xmm2
    movsd 24(%rcx, %r10, 8), %xmm3
    movsd 32(%rcx, %r10, 8), %xmm4
    movsd %xmm0, 120(%rsp)
    movsd %xmm1, 128(%rsp)
    movsd %xmm2, 136(%rsp)
    movsd %xmm3, 144(%rsp)
    movsd %xmm4, 152(%rsp)
    
    // Load flux right
    add $5, %r10
    movsd (%rcx, %r10, 8), %xmm0
    movsd 8(%rcx, %r10, 8), %xmm1
    movsd 16(%rcx, %r10, 8), %xmm2
    movsd 24(%rcx, %r10, 8), %xmm3
    movsd 32(%rcx, %r10, 8), %xmm4
    movsd %xmm0, 160(%rsp)
    movsd %xmm1, 168(%rsp)
    movsd %xmm2, 176(%rsp)
    movsd %xmm3, 184(%rsp)
    movsd %xmm4, 192(%rsp)
    
    // Compute mass_new
    movsd (%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 8(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 160(%rsp), %xmm1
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
    
    movsd 168(%rsp), %xmm1
    movsd 128(%rsp), %xmm2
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
    
    movsd 176(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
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
    
    movsd 184(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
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
    movsd 152(%rsp), %xmm2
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
    movsd %xmm0, (%rdx, %r9, 8)
    
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdx, %r9, 8)
    
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdx, %r9, 8)
    
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdx, %r9, 8)
    
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdx, %r9, 8)
    
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 40(%rdx, %r9, 8)
    
    inc %r8
    jmp .Lloop
    
.Lend:
    add $256, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
