    .text
    .globl histogram
histogram:
    # Save arguments in caller-saved registers
    movq %rdi, %r8       # n
    movq %rsi, %r9       # data
    movq %rdx, %r10      # nbins
    movq %rcx, %r11      # hist

    # Zero out hist array (nbins elements of 8 bytes)
    movq %r11, %rdi      # destination = hist
    movq %r10, %rcx      # count = nbins
    xorl %eax, %eax      # value = 0
    rep stosq             # zero nbins longs

    # Set up for increment phase
    movq %r8, %rcx       # n as loop counter
    movq %r9, %rsi       # data pointer
    movq %r11, %rdi      # hist pointer

    # If n < 4, skip the unrolled loop
    cmpq $4, %rcx
    jl  .Lremainder

    # Main unrolled loop: process 4 data elements per iteration
.Lunroll4:
    # Load 4 indices
    movq (%rsi), %rax
    movq 8(%rsi), %rdx
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11

    # Increment histogram entries
    addq $1, (%rdi,%rax,8)
    addq $1, (%rdi,%rdx,8)
    addq $1, (%rdi,%r10,8)
    addq $1, (%rdi,%r11,8)

    addq $32, %rsi       # advance data pointer by 4 longs
    subq $4, %rcx        # decrement remaining count by 4
    cmpq $4, %rcx
    jge .Lunroll4

    # Handle remaining elements (0 to 3)
.Lremainder:
    testq %rcx, %rcx
    jz  .Ldone
.Lremainder_loop:
    movq (%rsi), %rax
    addq $1, (%rdi,%rax,8)
    addq $8, %rsi
    decq %rcx
    jnz .Lremainder_loop

.Ldone:
    ret
