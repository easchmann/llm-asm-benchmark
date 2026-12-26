    .section .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V calling convention):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # data
    movq    %rdx, %r14      # nbins
    movq    %rcx, %r15      # hist

    # =========================================================================
    # Step 1: Zero out the histogram array
    # =========================================================================
    
    # Use AVX2 to zero out the histogram array
    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = 0
    
    # Initialize loop index (number of elements zeroed so far)
    xorq    %rcx, %rcx             # index into hist (in elements)
    
    .Lzero_loop:
    cmpq    %r14, %rcx
    jge     .Lzero_done
    
    # Calculate remaining elements
    movq    %r14, %rdx
    subq    %rcx, %rdx             # %rdx = nbins - index
    
    # If we have at least 4 elements remaining, use vector store
    cmpq    $4, %rdx
    jl      .Lzero_tail
    
    # Store 4 zero words (32 bytes)
    movq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax  # %rax = hist + index * 8
    vmovdqa %ymm0, (%rax)
    
    addq    $4, %rcx               # index += 4
    jmp     .Lzero_loop

    .Lzero_tail:
    # Handle remaining elements (1 to 3) with scalar stores
    testq   %rdx, %rdx
    je      .Lzero_done
    
    # Store individual zeros
    movq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    movq    $0, (%rax)
    addq    $1, %rcx
    
    cmpq    %r14, %rcx
    jge     .Lzero_done
    
    movq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    movq    $0, (%rax)
    addq    $1, %rcx
    
    cmpq    %r14, %rcx
    jge     .Lzero_done
    
    movq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    movq    $0, (%rax)

    .Lzero_done:
    
    # =========================================================================
    # Step 2: Main accumulation loop
    # =========================================================================
    
    # Initialize pointers
    movq    %r13, %rbx             # %rbx = pointer to current data element
    leaq    (%r13, %r12, 8), %r11  # %r11 = data + n * 8 (end pointer)
    
    .Lmain_loop:
    cmpq    %r11, %rbx
    jge     .Lmain_done
    
    # Calculate number of elements remaining
    movq    %r11, %rdx             # don't clobber %r11 yet
    subq    %rbx, %rdx             # %rdx = end - current (in bytes)
    shrq    $3, %rdx               # %rdx = (end - current) / 8 (number of elements)
    
    # If we have at least 4 elements remaining, process in unrolled blocks
    cmpq    $4, %rdx
    jl      .Lmain_tail
    
    # Process 4 elements in unrolled block
    # Element 0
    movq    (%rbx), %rax           # load data[i]
    leaq    (%r15, %rax, 8), %rcx  # %rcx = &hist[data[i]]
    lock addq $1, (%rcx)           # hist[data[i]]++
    
    # Element 1
    movq    8(%rbx), %rax          # load data[i+1]
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    
    # Element 2
    movq    16(%rbx), %rax         # load data[i+2]
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    
    # Element 3
    movq    24(%rbx), %rax         # load data[i+3]
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    
    addq    $32, %rbx              # advance by 4 elements (4 * 8 bytes)
    jmp     .Lmain_loop
    
    .Lmain_tail:
    # Handle remaining elements (1 to 3)
    testq   %rdx, %rdx
    je      .Lmain_done
    
    # Element 0
    movq    (%rbx), %rax
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    addq    $8, %rbx
    
    cmpq    $1, %rdx
    je      .Lmain_done
    
    # Element 1
    movq    (%rbx), %rax
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    addq    $8, %rbx
    
    cmpq    $2, %rdx
    je      .Lmain_done
    
    # Element 2
    movq    (%rbx), %rax
    leaq    (%r15, %rax, 8), %rcx
    lock addq $1, (%rcx)
    
    .Lmain_done:
    
    # =========================================================================
    # Epilogue: Restore saved registers and return
    # =========================================================================
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret

    .size histogram, .-histogram
