.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    cmp $1, %rdi
    jl .end
    cmp $3, %rsi
    jl .end
    
    movsd .LC0(%rip), %xmm7
    xor %r8, %r8
    
.step_loop:
    cmp %r8, %rdi
    jle .end
    
    # B phase: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    mov $1, %r9
    lea -1(%rsi), %r10
    
.b_loop:
    cmp %r10, %r9
    jge .a_phase
    
    movsd -8(%rdx, %r9, 8), %xmm0
    movsd (%rdx, %r9, 8), %xmm1
    movsd 8(%rdx, %r9, 8), %xmm2
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .b_loop
    
.a_phase:
    # A phase: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    mov $1, %r9
    
.a_loop:
    cmp %r10, %r9
    jge .next_step
    
    movsd -8(%rcx, %r9, 8), %xmm0
    movsd (%rcx, %r9, 8), %xmm1
    movsd 8(%rcx, %r9, 8), %xmm2
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .a_loop
    
.next_step:
    inc %r8
    jmp .step_loop
    
.end:
    ret

.section .rodata
.LC0:
    .double 3.0
