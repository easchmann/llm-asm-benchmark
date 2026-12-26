.globl jacobi1d
jacobi1d:
    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    testq %rdi, %rdi
    jle .exit
    
    cmpq $3, %rsi
    jl .exit
    
    pushq %rbx
    pushq %r12
    
    movq %rdi, %r8      // r8 = tsteps
    movq %rsi, %r9      // r9 = n
    movq %rdx, %r10     // r10 = A
    movq %rcx, %r11     // r11 = B
    leaq -1(%r9), %r12  // r12 = n - 1
    leaq -5(%r9), %rbx  // rbx = n - 5 (vector loop limit)
    
    // Preload 3.0
    movsd .three(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm15
    
.tstep_loop:
    // Update B from A
    movq $1, %rax
.update_b_vec:
    cmpq %rbx, %rax
    jg .update_b_scalar
    
    vmovupd -8(%r10, %rax, 8), %ymm0   // A[i-1:i+2]
    vmovupd (%r10, %rax, 8), %ymm1     // A[i:i+3]
    vmovupd 8(%r10, %rax, 8), %ymm2    // A[i+1:i+4]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm15, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r11, %rax, 8)
    
    addq $4, %rax
    jmp .update_b_vec
    
.update_b_scalar:
    cmpq %r12, %rax
    jge .update_a_start
    
    movsd -8(%r10, %rax, 8), %xmm0
    addsd (%r10, %rax, 8), %xmm0
    addsd 8(%r10, %rax, 8), %xmm0
    divsd %xmm14, %xmm0
    
    movsd %xmm0, (%r11, %rax, 8)
    
    incq %rax
    jmp .update_b_scalar
    
.update_a_start:
    // Update A from B
    movq $1, %rax
.update_a_vec:
    cmpq %rbx, %rax
    jg .update_a_scalar
    
    vmovupd -8(%r11, %rax, 8), %ymm0   // B[i-1:i+2]
    vmovupd (%r11, %rax, 8), %ymm1     // B[i:i+3]
    vmovupd 8(%r11, %rax, 8), %ymm2    // B[i+1:i+4]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm15, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r10, %rax, 8)
    
    addq $4, %rax
    jmp .update_a_vec
    
.update_a_scalar:
    cmpq %r12, %rax
    jge .update_a_done
    
    movsd -8(%r11, %rax, 8), %xmm0
    addsd (%r11, %rax, 8), %xmm0
    addsd 8(%r11, %rax, 8), %xmm0
    divsd %xmm14, %xmm0
    
    movsd %xmm0, (%r10, %rax, 8)
    
    incq %rax
    jmp .update_a_scalar
    
.update_a_done:
    decq %r8
    jnz .tstep_loop
    
    popq %r12
    popq %rbx
.exit:
    ret

.section .data
.three:
    .double 3.0
