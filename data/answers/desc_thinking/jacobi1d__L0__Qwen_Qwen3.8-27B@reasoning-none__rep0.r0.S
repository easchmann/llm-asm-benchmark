    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4

    # Constants: 1.0/3.0 as double
    .section .rodata
    .align 8
.Ldivide_by_3:
    .quad 0x3FCAE147AE147AE1    # 1.0/3.0 in IEEE 754 double

    .section .text

jacobi1d:
    # Arguments:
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
    pushq   %r8
    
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
    
    # Load 1/3.0 into XMM registers
    movsd   .Ldivide_by_3(%rip), %xmm0
    # We'll use this for division. Actually, let's think about this differently.
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # We can compute sum and then multiply by 1/3.0
    # Store 1/3.0 in a memory location we can reuse, or just reload each time.
    # Let's use a dedicated XMM register for the constant.
    
    # We'll use %xmm5 to hold 1.0/3.0 throughout
    # But we need to be careful with SSE registers - they're all volatile except maybe some?
    # In System V, %xmm0-%xmm7 are caller-saved, so we can use them freely.
    
    # Let me reconsider the approach. We need efficient vectorized code.
    # The loop body for B[i] reads A[i-1], A[i], A[i+1] and writes B[i].
    # The loop body for A[i] reads B[i-1], B[i], B[i+1] and writes A[i].
    
    # For vectorization with AVX (256-bit, 4 doubles per register):
    # We can process 4 elements at a time.
    
    # Let's use a simpler scalar approach first, then optimize if needed.
    # Actually, let's do a clean scalar implementation since it's more straightforward
    # and the problem doesn't require maximum optimization.
    
    # Outer loop: t from 0 to tsteps-1
    # We'll use %r15 as the counter, decrementing
    
    .Louter_loop_start:
    cmpq    $0, %r15
    je      .Ldone
    
    decq    %r15
    
    # Inner loop 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1 to n-2
    # Use %r9 as index i
    movq    $1, %r9
    movq    %r8, %r10    # r10 = n-1, we loop while i < n-1, i.e., i <= n-2
    
    # Preload 1/3.0
    movsd   .Ldivide_by_3(%rip), %xmm5
    
    .Linner_loop1:
    cmpq    %r10, %r9
    jge     .Linner_loop1_done
    
    # Load A[i-1], A[i], A[i+1]
    movq    %r13, %r11
    # r11 = A
    # A[i-1] = *(A + (i-1)*8)
    lea     (%r11, %r9, 8), %r11   # r11 = A + i*8
    movsd   -8(%r11), %xmm0         # A[i-1]
    movsd   (%r11), %xmm1           # A[i]
    movsd   8(%r11), %xmm2          # A[i+1]
    
    # Sum: xmm0 = A[i-1] + A[i]
    addsd   %xmm1, %xmm0
    # xmm0 = A[i-1] + A[i] + A[i+1]
    addsd   %xmm2, %xmm0
    
    # Divide by 3: multiply by 1/3
    mulsd   %xmm5, %xmm0
    
    # Store to B[i]
    movq    %r14, %r11
    lea     (%r11, %r9, 8), %r11
    movsd   %xmm0, (%r11)
    
    incq    %r9
    jmp     .Linner_loop1
    .Linner_loop1_done:
    
    # Inner loop 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1 to n-2
    movq    $1, %r9
    movq    %r8, %r10    # r10 = n-1
    
    .Linner_loop2:
    cmpq    %r10, %r9
    jge     .Linner_loop2_done
    
    # Load B[i-1], B[i], B[i+1]
    movq    %r14, %r11
    lea     (%r11, %r9, 8), %r11   # r11 = B + i*8
    movsd   -8(%r11), %xmm0         # B[i-1]
    movsd   (%r11), %xmm1           # B[i]
    movsd   8(%r11), %xmm2          # B[i+1]
    
    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd   %xmm5, %xmm0
    
    # Store to A[i]
    movq    %r13, %r11
    lea     (%r11, %r9, 8), %r11
    movsd   %xmm0, (%r11)
    
    incq    %r9
    jmp     .Linner_loop2
    .Linner_loop2_done:
    
    jmp     .Louter_loop_start
    
    .Ldone:
    # Restore callee-saved registers
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret
    
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
