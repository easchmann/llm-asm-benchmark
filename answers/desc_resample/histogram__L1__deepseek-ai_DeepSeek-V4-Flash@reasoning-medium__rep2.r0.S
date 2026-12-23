    .text
    .globl histogram
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          # n
    movq %rsi, %r13          # data
    movq %rdx, %r15          # nbins
    movq %rcx, %r12          # hist

    # ---- Zero out hist ----
    testq %r15, %r15
    jz zero_done
    movq %r15, %rax          # nbins remaining
    vpxor %ymm0, %ymm0, %ymm0
    movq %r12, %r9           # current write pointer

    movq %rax, %rdx          # copy for group count
    shrq $2, %rdx            # groups of 4 longs (32 bytes)
    jz zero_rem
zero_loop:
    vmovdqu %ymm0, (%r9)
    addq $32, %r9
    decq %rdx
    jnz zero_loop
zero_rem:
    andq $3, %rax            # remaining 0..3 longs
    jz zero_done
zero_rem_loop:
    movq $0, (%r9)
    addq $8, %r9
    decq %rax
    jnz zero_rem_loop
zero_done:
    # r12 still holds original hist pointer

    # ---- Counting loop ----
    movq %r13, %r8           # data pointer
    movq %r14, %r10          # n counter
    movq %r12, %r9           # hist base

count_loop:
    cmpq $4, %r10
    jl count_rem

    # Load 4 data values (64-bit each)
    movq (%r8), %rax
    movq 8(%r8), %rbx
    movq 16(%r8), %rcx
    movq 24(%r8), %rdx

    # Increment corresponding histogram entries
    leaq (%r9,%rax,8), %rdi
    incq (%rdi)

    leaq (%r9,%rbx,8), %rdi
    incq (%rdi)

    leaq (%r9,%rcx,8), %rdi
    incq (%rdi)

    leaq (%r9,%rdx,8), %rdi
    incq (%rdi)

    addq $32, %r8            # advance data pointer by 4 longs
    subq $4, %r10
    jmp count_loop

count_rem:
    testq %r10, %r10
    jz done
count_rem_loop:
    movq (%r8), %rax
    leaq (%r9,%rax,8), %rdi
    incq (%rdi)
    addq $8, %r8
    decq %r10
    jnz count_rem_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
