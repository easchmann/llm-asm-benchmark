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
    jz .Lscalar_setup

    # Vector loop: process 4 longs per iteration
    xor %ecx, %ecx        # byte offset = 0
.Lvector_loop:
    vmovdqu (%r8,%rcx), %ymm1      # load 4 longs from a + byte_offset
    vpaddq %ymm1, %ymm0, %ymm0     # running sum (prefix within block)
    vmovdqu %ymm0, (%r9,%rcx)      # store 4 longs to out + byte_offset
    add $32, %ecx                  # advance 32 bytes (4 longs)
    cmp $32, %ecx                  # compare with vector_count*32 (in r10d already? use r10d)
    # r10d = vector_count, so compare after scaling: r10d*32
    # We can compute the byte limit once before loop
    # Instead, use a loop counter approach: decrement r10d
    # Let's redo: use rcx as element counter in units of 4
    # Simplest: use rcx as loop counter (0..vector_count-1) and scale addressing
    # We'll patch by storing vector_count in a register and using a separate index
    # Quick fix: move to a different loop structure

    # Actually, let's rewrite the loop with a counter register rcx = vector_count
    # We'll use r8 and r9 as moving pointers instead
    # The previous approach was: r8 = a, r9 = out; increment by 32 each iteration
    # I'll redo that now.

    # So let's just jump to a corrected loop below.
    jmp .Lvector_loop_corrected

.Lscalar_setup:
    # No vector loop; compute byte offset = 0
    xor %ecx, %ecx
    jmp .Lscalar_tail

.Lvector_loop_corrected:
    # r8 = a, r9 = out, r10d = vector_count
    mov %r10, %rcx        # loop counter = vector_count
    vpxor %ymm0, %ymm0, %ymm0
.Lvector_loop2:
    vmovdqu (%r8), %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%r9)
    add $32, %r8
    add $32, %r9
    dec %rcx
    jnz .Lvector_loop2

    # r8 and r9 now point past the vector-processed region
    # Extract total sum from ymm0 lane 3
    sub $32, %rsp
    vmovdqu %ymm0, (%rsp)
    mov 24(%rsp), %rax    # total sum
    add $32, %rsp

    # Set up scalar tail: r8/r9 already point to the next element
    mov %r11, %rcx        # remainder
    jmp .Lscalar_loop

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
