    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments per System V AMD64 ABI:
    #   rdi  = n (long)
    #   xmm0 = a (double)
    #   rdx  = x (double *)

    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12

    # r12 = n (we will use rdi as the loop counter and decrement it)
    movq %rdi, %r12

    # Broadcast scalar a from xmm0 to ymm1
    vbroadcastsd %xmm0, %ymm1

    # x pointer is in rdx, n is in rdi
    # Check if we have at least 4 elements for the AVX vector loop
    cmpq $4, %rdi
    jl  .Ltail_entry

.Lvector_loop:
    # Load 4 doubles (32 bytes) from [rdx] into ymm0 (unaligned)
    vmovupd (%rdx), %ymm0
    # Multiply each element by a (broadcast in ymm1)
    vmulpd %ymm0, %ymm1, %ymm0
    # Store result back to [rdx]
    vmovupd %ymm0, (%rdx)
    # Advance pointer by 32 bytes (4 doubles)
    addq $32, %rdx
    # Decrement counter by 4
    subq $4, %rdi
    # Check if we can do another vector iteration
    cmpq $4, %rdi
    jge .Lvector_loop

.Ltail_entry:
    # If no elements remaining, skip tail
    testq %rdi, %rdi
    je .Ldone

.Ltail_loop:
    # Load one double from [rdx] into xmm0
    movsd (%rdx), %xmm0
    # Multiply by a (xmm1 holds a in its low 64 bits)
    mulsd %xmm1, %xmm0
    # Store result back to [rdx]
    movsd %xmm0, (%rdx)
    # Advance pointer by 8 bytes
    addq $8, %rdx
    # Decrement counter by 1
    subq $1, %rdi
    # Check if more elements
    testq %rdi, %rdi
    jne .Ltail_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq %r12
    popq %rbx
    # Good practice: clear upper bits of ymm registers after using AVX
    vzeroupper
    ret

    .size scal, .-scal
