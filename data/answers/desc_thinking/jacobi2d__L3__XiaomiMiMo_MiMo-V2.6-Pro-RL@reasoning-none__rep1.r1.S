    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Arguments:
    // rdi = tsteps
    // rsi = n
    // rdx = A
    // rcx = B

    // Defensive checks
    test %rdi, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone

    // Preserve callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Initialize arguments
    mov %rdi, %r11          // r11 = tsteps
    mov %rsi, %r15          // r15 = n
    mov %rdx, %r12          // r12 = A (Src)
    mov %rcx, %r13          // r13 = B (Dst)
    
    // Row stride = n * 8
    lea (,%rsi,8), %r14     // r14 = 8*n
    
    // Negative stride = -n * 8
    lea (,%rsi,8), %rax
    neg %rax
    mov %rax, %rsi          // rsi = -8*n
    
    // Constant 0.2
    movabs $0x3FC999999999999A, %rax
    movq %rax, %xmm15

.Ltsteps:
    mov $2, %r10            // Pass counter (2 passes per tstep)

.Lpasses:
    // Setup row 1 pointers
    lea 8(%r12, %r14), %rbx // Src[1][1]
    lea 8(%r13, %r14), %rcx // Dst[1][1]
    
    mov $1, %rbp            // Row index i

.Lrows:
    // Inner loop count (columns 1 to n-2)
    mov %r15, %rdi
    sub $2, %rdi            // count = n - 2
    
    // Scalar end pointer
    lea (%rbx, %rdi, 8), %r9 // Src End
    
    // Vector limit (stop when < 4 items left)
    lea -32(%r9), %r8       // Vec Limit

.Lcols_vec:
    cmp %rbx, %r8
    jl .Lcols_sca
    
    // Load neighbors
    vmovupd (%rbx), %ymm0       // Center
    vmovupd -8(%rbx), %ymm1     // Left
    vmovupd 8(%rbx), %ymm2      // Right
    vmovupd (%rbx, %r14), %ymm3 // Down
    vmovupd (%rbx, %rsi), %ymm4 // Up
    
    // Sum and multiply by 0.2
    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    
    vmulpd %ymm15, %ymm5, %ymm5
    
    // Store result
    vmovupd %ymm5, (%rcx)
    
    add $32, %rbx
    add $32, %rcx
    jmp .Lcols_vec

.Lcols_sca:
    // Decode the end pointer back to the scalar limit
    // (r8 was r9 - 32, so r9 is the scalar end)
    // We use r9 directly here.
.Lcols_sca_loop:
    cmp %rbx, %r9
    je .Lrows_next
    
    movsd (%rbx), %xmm0
    movsd -8(%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    movsd (%rbx, %r14), %xmm3
    movsd (%rbx, %rsi), %xmm4
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd %xmm15, %xmm0
    
    movsd %xmm0, (%rcx)
    
    add $8, %rbx
    add $8, %rcx
    jmp .Lcols_sca_loop

.Lrows_next:
    // Move to the next row
    // Current rbx is at -> Src[i][n-1]
    // Next row Src[i+1][1] is at -> rbx + 16
    add $16, %rbx
    add $16, %rcx
    
    inc %rbp
    
    // Check if we've processed up to row n-2
    // Condition to continue: i < n-1
    mov %r15, %rax
    dec %rax                // n-1
    cmp %rax, %rbp
    jl .Lrows
    
    // Pass finish
    xchg %r12, %r13          // Swap Src and Dst
    dec %r10
    jnz .Lpasses
    
    // Tstep finish
    dec %r11
    jnz .Ltsteps
    
    // Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Ldone:
    ret
