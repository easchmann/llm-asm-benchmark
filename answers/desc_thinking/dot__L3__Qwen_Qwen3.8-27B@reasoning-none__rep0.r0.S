    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return in xmm0

    # Save n and compute loop bounds
    # We will process elements in chunks.
    # Use a simple scalar loop with SSE2 for clarity and correctness.
    # Since n >= 1, we can handle at least one element.

    # We'll use a loop that processes 1 element at a time (scalar double multiply-add)
    # This is simple and correct. For performance, we could use wider vectors,
    # but the problem doesn't specify performance requirements beyond correctness.

    # Actually, let's use a more efficient approach with SSE2 to process 2 doubles at a time
    # (since each XMM register holds 2 doubles).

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
    # Align to 16-byte boundary for x and y? Not necessary for correctness.
    # Let's just do a simple loop.

    # If n < 2, go to scalar tail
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
    # We can use addsd for the low part
    addsd   %xmm1, %xmm0

.Ldone:
    # Result is in xmm0
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   dot, .-dot
