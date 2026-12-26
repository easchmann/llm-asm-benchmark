.globl prefix_sum
prefix_sum:
    # Inputs: rdi = n, rsi = a, rdx = out
    # n >= 1, a and out do not overlap

    # Save callee-saved registers we might use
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
    jz .Lscalar_tail

    # Vector loop
    xor %ecx, %ecx        # loop counter i = 0
.Lvector_loop:
    vmovdqu (%r8,%rcx,8), %ymm1    # load 4 longs from a + 8*i (i steps by 4 in elements)
    vpaddq %ymm1, %ymm0, %ymm0     # running sum (prefix within block)
    vmovdqu %ymm0, (%r9,%rcx,8)    # store 4 longs to out + 8*i

    add $4, %ecx          # i += 4 (elements)
    cmp %r10d, %ecx
    jl .Lvector_loop

    # After vector loop, r8/r9 still point at start; we need to advance to end of vector section
    # Compute byte offset = vector_count * 32
    mov %r10, %rax
    shl $5, %rax          # rax = vector_count * 32
    add %rax, %r8         # r8 = a + vector_count*32
    add %rax, %r9         # r9 = out + vector_count*32

    # Extract total sum from vector lane 3 (highest 64-bit lane)
    # Store ymm0 to stack, take byte offset 24
    sub $32, %rsp
    vmovdqu %ymm0, (%rsp)
    mov 24(%rsp), %rax    # rax = total sum
    add $32, %rsp

.Lscalar_tail:
    # Handle remaining elements
    xor %ecx, %ecx        # j = 0
    test %r11, %r11
    jz .Ldone

.Lscalar_loop:
    mov (%r8,%rcx,8), %r12   # r12 = a[vector_count*4 + j]
    add %r12, %rax           # total sum += a[j]
    mov %rax, (%r9,%rcx,8)   # out[vector_count*4 + j] = total
    inc %ecx
    cmp %r11d, %ecx
    jl .Lscalar_loop

.Ldone:
    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
