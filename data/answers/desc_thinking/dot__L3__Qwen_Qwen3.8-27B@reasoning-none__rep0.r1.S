    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return in xmm0

    # Save registers we'll clobber
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Set up pointers
    mov     %rsi, %r12      # r12 = x pointer
    mov     %rdx, %r13      # r13 = y pointer
    mov     %rdi, %r14      # r14 = n (count)

    # Initialize accumulator to zero
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0 + i*0.0i

    # Main loop: process 2 doubles at a time when possible
    # Check if n >= 2
.Lalign:
    cmp     $2, %r14
    jl      .Ltail

.Lmain:
    # Load 2 doubles from x and y
    movupd  (%r12), %xmm1   # xmm1 = x[i], x[i+1]
    movupd  (%r13), %xmm2   # xmm2 = y[i], y[i+1]

    # Multiply and add
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    # Update pointers and count
    addq    $16, %r12
    addq    $16, %r13
    subq    $2, %r14

    # Check if we can do another pair
    cmp     $2, %r14
    jge     .Lmain

    # Tail: process remaining 1 element if any
.Ltail:
    cmp     $1, %r14
    jl      .Ldone

    # Process 1 remaining element
    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    # Add just the low element
    addsd   %xmm1, %xmm0

.Ldone:
    # Now we have the sum of two doubles in xmm0 (low and high)
    # We need to add them together to get the final scalar result
    movhpd  %xmm0, %xmm1    # xmm1 = high double from xmm0
    addsd   %xmm1, %xmm0    # xmm0 = low + high

    # Result is in xmm0
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   dot, .-dot
