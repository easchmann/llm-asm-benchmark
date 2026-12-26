.globl prefix_sum
prefix_sum:
    # Inputs: rdi = n, rsi = a, rdx = out
    # n >= 1, a and out do not overlap

    # Save callee-saved registers we use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Compute vector_count = n / 4, remainder = n & 3
    mov %rdi, %r10        # r10 = n
    shr $2, %r10          # r10 = n / 4 (vector_count)
    mov %rdi, %r11
    and $3, %r11          # r11 = remainder

    # Set up pointers
    mov %rsi, %r8         # r8 = a
    mov %rdx, %r9         # r9 = out

    # Initialize vector sum to zero
    vpxor %ymm0, %ymm0, %ymm0

    # Check if vector loop is needed
    test %r10, %r10
    jz .Lscalar_start

    # Vector loop: process 4 longs per iteration
    mov %r10, %rcx        # loop counter = vector_count
.Lvector_loop:
    vmovdqu (%r8), %ymm1      # load 4 longs from a
    vpaddq %ymm1, %ymm0, %ymm0     # running sum (prefix within block)
    vmovdqu %ymm0, (%r9)      # store 4 longs to out
    add $32, %r8              # advance 32 bytes (4 longs)
    add $32, %r9
    dec %rcx
    jnz .Lvector_loop

    # Extract total sum from ymm0 lane 3 (the last element in the vector)
    sub $32, %rsp
    vmovdqu %ymm0, (%rsp)
    mov 24(%rsp), %rax    # total sum
    add $32, %rsp

    # Scalar tail: process remaining remainder elements
    mov %r11, %rcx        # remainder
    jmp .Lscalar_loop

.Lscalar_start:
    # No vector loop, so total sum starts at 0
    xor %eax, %eax
    mov %r11, %rcx        # remainder

.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    mov (%r8), %r12
    add %r12, %rax
    mov %rax, (%r9)
    add $8, %r8
    add $8, %r9
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
