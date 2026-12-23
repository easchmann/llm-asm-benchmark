    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    # rdi = n (long)
    # rsi = a (const long *)
    # rdx = out (long *)

    # One prefix sum cannot be vectorized in a standard dependency chain 
    # (out[i] = out[i-1] + a[i]). However, we can improve instruction 
    # level parallelism and reduce loop overhead by unrolling.
    #
    # Registers used:
    # rax: running sum
    # rcx: loop index counter
    
    xorq    %rcx, %rcx      # i = 0
    xorq    %rax, %rax      # sum = 0
    
    # Align loop body (optional but good for performance)
    .align 16

.loop_body:
    # Check if we have at least 4 elements left
    movq    %rdi, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .loop_remainder

    # Unrolled iteration 1
    addq    (%rsi, %rcx, 8), %rax  # rax += a[i]
    movq    %rax, (%rdx, %rcx, 8)  # out[i] = rax
    
    # Unrolled iteration 2
    addq    8(%rsi, %rcx, 8), %rax # rax += a[i+1]
    movq    %rax, 8(%rdx, %rcx, 8) # out[i+1] = rax

    # Unrolled iteration 3
    addq    16(%rsi, %rcx, 8), %rax
    movq    %rax, 16(%rdx, %rcx, 8)

    # Unrolled iteration 4
    addq    24(%rsi, %rcx, 8), %rax
    movq    %rax, 24(%rdx, %rcx, 8)

    addq    $4, %rcx        # i += 4
    jmp     .loop_body

.loop_remainder:
    # Process the remaining elements (0 to 3) one by one
    cmpq    %rdi, %rcx
    jge     .done

    addq    (%rsi, %rcx, 8), %rax
    movq    %rax, (%rdx, %rcx, 8)
    
    incq    %rcx
    jmp     .loop_remainder

.done:
    ret

    .size prefix_sum, .-prefix_sum
