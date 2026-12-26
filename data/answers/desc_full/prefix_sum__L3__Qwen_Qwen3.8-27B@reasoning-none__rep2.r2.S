    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n
    # rsi = a
    # rdx = out
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    # Move arguments into callee-saved registers
    # r12 = n
    # r13 = a pointer
    # r14 = out pointer
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    
    # n is at least 1
    
    # Load first element and compute running sum
    movq    (%r13), %rax
    movq    %rax, (%r14)
    # running_sum = a[0]
    movq    %rax, %rcx
    
    # If n == 1, we're done
    cmpq    $1, %r12
    jle     .Ldone
    
    # Now process remaining elements from index 1 to n-1
    # r12 = n - 1 remaining elements to process
    decq    %r12
    
    # Advance pointers to start from index 1
    leaq    8(%r13), %r13    # r13 now points to a[1]
    leaq    8(%r14), %r14    # r14 now points to out[1]
    # rcx = running_sum (sum of a[0..0])
    
    # Main loop: process 4 elements at a time
.Lmain_loop_4:
    cmpq    $4, %r12
    jl      .Ltail_4
    
    # Process 4 elements serially
    # Element at a[0] of current chunk
    movq    0(%r13), %rax
    addq    %rax, %rcx
    movq    %rcx, 0(%r14)
    
    # Element at a[1]
    movq    8(%r13), %rax
    addq    %rax, %rcx
    movq    %rcx, 8(%r14)
    
    # Element at a[2]
    movq    16(%r13), %rax
    addq    %rax, %rcx
    movq    %rcx, 16(%r14)
    
    # Element at a[3]
    movq    24(%r13), %rax
    addq    %rax, %rcx
    movq    %rcx, 24(%r14)
    
    # Advance pointers
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12
    
    # Check if more 4-element chunks
    cmpq    $4, %r12
    jge     .Lmain_loop_4

.Ltail_4:
    # Handle remaining 1-3 elements serially
.Ltail_loop:
    cmpq    $0, %r12
    jle     .Ldone
    
    # Load a element
    movq    (%r13), %rax
    addq    %rax, %rcx
    movq    %rcx, (%r14)
    
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    
    jne     .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size prefix_sum, .-prefix_sum
