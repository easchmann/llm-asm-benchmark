    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $56, %rsp
    
    # Load arguments
    movq    %rdi, %r15     # tsteps
    movq    %rsi, %r14     # n
    movq    %rdx, %r12     # A
    movq    %rcx, %r13     # B
    
    # Compute n*n
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r11     # n*n
    
    # n*8 and n*n*8
    movq    %r14, %rax
    salq    $3, %rax       # n*8
    movq    %rax, %r10     # n*8 (bytes)
    movq    %r11, %rax
    salq    $3, %rax       # n*n*8
    movq    %rax, %r9      # n*n*8 (bytes)
    
    # If tsteps == 0, return (problem says >= 1, but be safe)
    testq   %r15, %r15
    je      .L_done
    
    # If n < 3, return (problem says >= 3, but be safe)
    cmpq    $3, %r14
    jl      .L_done
    
    # Preload constants
    leaq    .L_const0125(%rip), %rax
    movsd   (%rax), %xmm8
    
    leaq    .L_const025(%rip), %rax
    movsd   (%rax), %xmm9
    
    # tsteps loop
    .L_tsteps:
    # Pass 1: A -> B
    # Pass 2: B -> A
    
    # i loop
    movq    $1, %rbx
    .L_i1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbx
    jg      .L_done_i1
    
    # j loop
    movq    $1, %rbp
    .L_j1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbp
    jg      .L_next_i1
    
    # base = (i*n + j)*n
    movq    %rbx, %rax
    imulq   %r14, %rax     # i*n
    addq    %rbp, %rax     # i*n + j
    imulq   %r14, %rax     # (i*n + j)*n
    
    # src_base = A + base*8, dst_base = B + base*8
    leaq    (%r12, %rax, 8), %rsi
    leaq    (%r13, %rax, 8), %rdx
    
    # k loop
    movq    $1, %r8
    .L_k1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %r8
    jg      .L_next_j1
    
    # ptr = src_base + k*8
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rsi, %rax
    
    # Load center
    movsd   (%rax), %xmm0
    
    # Load 6 neighbors
    # k-1: offset -8
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    
    # k+1: offset +8
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    
    # i-1: offset -n*n*8 (stored in r9)
    movq    %rax, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm3
    
    # i+1: offset +n*n*8
    movq    %rax, %rcx
    addq    %r9, %rcx
    movsd   (%rcx), %xmm4
    
    # j-1: offset -n*8
    movq    %rax, %rcx
    subq    %r10, %rcx
    movsd   (%rcx), %xmm5
    
    # j+1: offset +n*8
    movq    %rax, %rcx
    addq    %r10, %rcx
    movsd   (%rcx), %xmm6
    
    # Sum the 6 neighbors
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    
    # result = 0.25 * center + 0.125 * sum_neighbors
    mulsd   %xmm9, %xmm0     # 0.25 * center
    mulsd   %xmm8, %xmm2     # 0.125 * sum_neighbors
    addsd   %xmm2, %xmm0     # total
    
    # Store to dst
    # dst address = dst_base + k*8
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rdx, %rax
    movsd   %xmm0, (%rax)
    
    # Next k
    addq    $1, %r8
    jmp     .L_k1
    
    .L_next_j1:
    addq    $1, %rbp
    jmp     .L_j1
    
    .L_next_i1:
    addq    $1, %rbx
    jmp     .L_i1
    
    .L_done_i1:
    # Pass 2: B -> A (swap src and dst)
    # src = r13 (B), dst = r12 (A)
    
    movq    $1, %rbx
    .L_i2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbx
    jg      .L_done_i2
    
    movq    $1, %rbp
    .L_j2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbp
    jg      .L_next_i2
    
    movq    %rbx, %rax
    imulq   %r14, %rax     # i*n
    addq    %rbp, %rax     # i*n + j
    imulq   %r14, %rax     # (i*n + j)*n
    
    leaq    (%r13, %rax, 8), %rsi
    leaq    (%r12, %rax, 8), %rdx
    
    movq    $1, %r8
    .L_k2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %r8
    jg      .L_next_j2
    
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rsi, %rax
    
    movsd   (%rax), %xmm0
    
    # k-1
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    
    # k+1
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    
    # i-1
    movq    %rax, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm3
    
    # i+1
    movq    %rax, %rcx
    addq    %r9, %rcx
    movsd   (%rcx), %xmm4
    
    # j-1
    movq    %rax, %rcx
    subq    %r10, %rcx
    movsd   (%rcx), %xmm5
    
    # j+1
    movq    %rax, %rcx
    addq    %r10, %rcx
    movsd   (%rcx), %xmm6
    
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    
    mulsd   %xmm9, %xmm0
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm0
    
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rdx, %rax
    movsd   %xmm0, (%rax)
    
    addq    $1, %r8
    jmp     .L_k2
    
    .L_next_j2:
    addq    $1, %rbp
    jmp     .L_j2
    
    .L_next_i2:
    addq    $1, %rbx
    jmp     .L_i2
    
    .L_done_i2:
    # Decrement tsteps
    subq    $1, %r15
    testq   %r15, %r15
    jne     .L_tsteps
    
    .L_done:
    # Restore stack
    addq    $56, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 16
    .L_const0125:
    .quad   0x3FC0000000000000    # 0.125
    .L_const025:
    .quad   0x3FD0000000000000    # 0.25

