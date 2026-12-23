    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    # %rdi = n
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)

    # We don't need to save any callee-saved registers for this simple loop.
    # However, %rdi, %rsi, %rdx are caller-saved in the loop context we create.
    # We will use %rcx as the loop counter.
    
    movq %rdi, %rcx       # loop counter = n
    
    # Check if n is odd
    testq $1, %rcx
    jz .Leven
    
    # Handle the first (odd) element
    movq (%rsi), %rax
    popcntq %rax, %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx
    
.Leven:
    # Main loop: process 2 elements at a time
    # %rcx is now even
.Lloop:
    cmpq $2, %rcx
    jl .Lend
    
    # Process first of the pair
    movq (%rsi), %rax
    popcntq %rax, %rax
    movq %rax, (%rdx)
    
    # Process second of the pair
    movq 8(%rsi), %rax
    popcntq %rax, %rax
    movq %rax, 8(%rdx)
    
    # Advance pointers and counter
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx
    
    jmp .Lloop
    
.Lend:
    ret

    .size popcount, .-popcount
