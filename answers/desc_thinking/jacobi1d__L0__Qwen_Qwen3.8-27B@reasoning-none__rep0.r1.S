    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4

    # Constant: 1.0/3.0 as IEEE 754 double
    .section .rodata
    .align 8
.Ldivide_by_3:
    .quad 0x3FCAE147AE147AE1

    .section .text

jacobi1d:
    # Arguments (System V ABI):
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (pointer)
    # %rcx = B (pointer)
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # %r12 = n
    movq    %rsi, %r12
    # %r13 = A
    movq    %rdx, %r13
    # %r14 = B
    movq    %rcx, %r14
    # %r15 = tsteps
    movq    %rdi, %r15
    
    # Compute n-1
    # %r8 = n - 1
    movq    %r12, %r8
    decq    %r8
    
    # Preload 1/3.0 into %xmm5 (we'll keep it there throughout)
    movsd   .Ldivide_by_3(%rip), %xmm5
    
    # Outer loop: t from 0 to tsteps-1
    .Louter_loop_start:
    cmpq    $0, %r15
    je      .Ldone
    
    decq    %r15
    
    # Inner loop 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1 to n-2
    # Use %r9 as index i, %r10 = n-1 (upper bound exclusive)
    movq    $1, %r9
    movq    %r8, %r10
    
    .Linner_loop1:
    cmpq    %r10, %r9
    jge     .Linner_loop1_done
    
    # Compute A + i*8
    lea     (%r13, %r9, 8), %r11   # r11 = A + i*8
    
    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%r11), %xmm0         # A[i-1]
    movsd   (%r11), %xmm1           # A[i]
    movsd   8(%r11), %xmm2          # A[i+1]
    
    # Sum: xmm0 = A[i-1] + A[i]
    addsd   %xmm1, %xmm0
    # xmm0 = A[i-1] + A[i] + A[i+1]
    addsd   %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd   %xmm5, %xmm0
    
    # Store to B[i]
    lea     (%r14, %r9, 8), %r11    # r11 = B + i*8
    movsd   %xmm0, (%r11)
    
    incq    %r9
    jmp     .Linner_loop1
    .Linner_loop1_done:
    
    # Inner loop 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1 to n-2
    movq    $1, %r9
    movq    %r8, %r10
    
    .Linner_loop2:
    cmpq    %r10, %r9
    jge     .Linner_loop2_done
    
    # Compute B + i*8
    lea     (%r14, %r9, 8), %r11    # r11 = B + i*8
    
    # Load B[i-1], B[i], B[i+1]
    movsd   -8(%r11), %xmm0         # B[i-1]
    movsd   (%r11), %xmm1           # B[i]
    movsd   8(%r11), %xmm2          # B[i+1]
    
    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd   %xmm5, %xmm0
    
    # Store to A[i]
    lea     (%r13, %r9, 8), %r11    # r11 = A + i*8
    movsd   %xmm0, (%r11)
    
    incq    %r9
    jmp     .Linner_loop2
    .Linner_loop2_done:
    
    jmp     .Louter_loop_start
    
    .Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret
    
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
