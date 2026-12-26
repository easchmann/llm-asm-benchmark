    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .section .rodata
.Lone_third:
    .quad 0x3FC5555555555555  # 1/3 in double precision

    .section .text
jacobi1d:
    # System V calling convention:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)

    # Save callee-saved registers we'll use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11

    mov    %rdi, %r12      # r12 = tsteps
    mov    %rsi, %r13      # r13 = n
    mov    %rdx, %r14      # r14 = A
    mov    %rcx, %r15      # r15 = B

    # Number of interior points: i from 1 to n-2 inclusive
    # count = n - 2
    lea    -2(%r13), %r11  # r11 = n - 2

    # Load 1/3 constant
    movq   .Lone_third(%rip), %xmm3

    # Outer loop over tsteps
    test   %r12, %r12
    jle    .Ldone

.Louter_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # For i=1: A[0], A[1], A[2] -> B[1]
    
    # Pointers:
    # A[i-1] starts at A[0]
    # A[i] starts at A[1]
    # A[i+1] starts at A[2]
    # B[i] starts at B[1]
    
    mov    %r14, %rax      # rax = A[0]
    mov    %r15, %rbx      # rbx = B[0]
    mov    %r11, %rcx      # rcx = counter (n-2)
    
    test   %rcx, %rcx
    jle    .Lphase1_done

.Lphase1_loop:
    # rax points to A[i-1]
    # A[i] is at rax+8
    # A[i+1] is at rax+16
    # B[i] is at rbx+8 (since rbx starts at B[0])
    
    movsd  0(%rax), %xmm0   # A[i-1]
    movsd  8(%rax), %xmm1   # A[i]
    movsd  16(%rax), %xmm2  # A[i+1]
    
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm0
    
    # Store to B[i] which is at rbx+8
    movsd  %xmm0, 8(%rbx)
    
    # Advance pointers by 8 (next i)
    add    $8, %rax
    add    $8, %rbx
    dec    %rcx
    jne    .Lphase1_loop
.Lphase1_done:

    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    # For i=1: B[0], B[1], B[2] -> A[1]
    
    # Pointers:
    # B[i-1] starts at B[0]
    # B[i] starts at B[1]
    # B[i+1] starts at B[2]
    # A[i] starts at A[1]
    
    mov    %r15, %rax      # rax = B[0]
    mov    %r14, %rbx      # rbx = A[0]
    mov    %r11, %rcx      # rcx = counter (n-2)
    
    test   %rcx, %rcx
    jle    .Lphase2_done

.Lphase2_loop:
    # rax points to B[i-1]
    # B[i] is at rax+8
    # B[i+1] is at rax+16
    # A[i] is at rbx+8 (since rbx starts at A[0])
    
    movsd  0(%rax), %xmm0   # B[i-1]
    movsd  8(%rax), %xmm1   # B[i]
    movsd  16(%rax), %xmm2  # B[i+1]
    
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm0
    
    # Store to A[i] which is at rbx+8
    movsd  %xmm0, 8(%rbx)
    
    # Advance pointers by 8 (next i)
    add    $8, %rax
    add    $8, %rbx
    dec    %rcx
    jne    .Lphase2_loop
.Lphase2_done:

    # Decrement tsteps
    dec    %r12
    jne    .Louter_loop

.Ldone:
    # Restore registers
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size jacobi1d, .-jacobi1d
