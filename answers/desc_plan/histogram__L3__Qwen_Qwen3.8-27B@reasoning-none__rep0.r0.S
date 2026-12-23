    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers we will use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Store arguments into stable registers
    mov    %rdi, %r12    # n
    mov    %rsi, %r13    # data pointer
    mov    %rdx, %r15    # nbins (not really needed for logic, but saved)
    mov    %rcx, %r14    # hist pointer

    # Zero out the hist array since we need to build counts from scratch
    # hist has nbins elements of 64-bit each, so total bytes = nbins * 8
    # Use rep stosq for zeroing
    mov    %r15, %rcx    # counter = nbins
    xor    %rax, %rax    # value to store = 0
    lea    (%r14), %rdi  # destination = hist
    rep    stosq

    # Main loop: iterate through data
    # %rbx = current index (0 to n-1)
    xor    %rbx, %rbx    # index = 0

.Lloop:
    cmp    %r12, %rbx
    je     .Ldone

    # Load data[index]
    mov    (%r13, %rbx, 8), %rax

    # Calculate hist[data[index]] address
    lea    (%r14, %rax, 8), %rdi

    # Increment hist[data[index]]
    inc    (%rdi)

    # Next index
    inc    %rbx
    jmp    .Lloop

.Ldone:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx

    ret

    .size histogram, .-histogram
