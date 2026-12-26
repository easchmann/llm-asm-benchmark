.globl popcount
.text

popcount:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13

    # Save original arguments
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = a
    movq %rdx, %r13          # r13 = counts

    # Main vectorized loop - processes 4 elements at a time
    cmpq $4, %rdi
    jb  .Ltail               # if n < 4, skip to scalar tail

.Lmain_loop:
    # Load 4 × 64-bit values
    vmovdqu (%rsi), %ymm0
    vextracti128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1

    # Extract element 0
    vmovq %xmm0, %rax
    popcnt %rax, %rax

    # Extract element 1
    vpextrq $1, %xmm0, %rcx
    popcnt %rcx, %rcx

    # Extract element 2
    vmovq %xmm1, %r8
    popcnt %r8, %r8

    # Extract element 3
    vpextrq $1, %xmm1, %r9
    popcnt %r9, %r9

    # Store results
    movq %rax, (%rdx)
    movq %rcx, 8(%rdx)
    movq %r8, 16(%rdx)
    movq %r9, 24(%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi

    cmpq $4, %rdi
    jae .Lmain_loop

.Ltail:
    # Handle remaining 0-3 elements
    testq %rdi, %rdi
    jz .Ldone

.Ltail_loop:
    movq (%rsi), %rax
    popcnt %rax, %rax
    movq %rax, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
