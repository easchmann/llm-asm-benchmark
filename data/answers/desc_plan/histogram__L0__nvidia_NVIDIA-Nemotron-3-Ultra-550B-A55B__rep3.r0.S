.section .text
.globl histogram
.type histogram, @function
histogram:
    # Prologue: save callee-saved registers (6 × 8 = 48 bytes, keeps 16-byte alignment)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r15          # hist

    # ------------------------------------------------------------------
    # Zero hist using AVX2 (256-bit stores = 4 elements per instruction)
    # ------------------------------------------------------------------
    vpxor %ymm0, %ymm0, %ymm0          # YMM0 = all zeros

    movq $0, %rax                      # element index
    movq %r14, %rcx                    # nbins
    shrq $2, %rcx                      # rcx = nbins / 4 (number of 4-element chunks)
    testq %rcx, %rcx
    jz .Lzero_remainder

.Lzero_main:
    vmovdqu %ymm0, (%r15, %rax, 8)     # store 4 zeros (unaligned, no alignment req.)
    addq $4, %rax
    decq %rcx
    jnz .Lzero_main

.Lzero_remainder:
    movq %r14, %rcx
    andq $3, %rcx                      # rcx = nbins % 4
    testq %rcx, %rcx
    jz .Lzero_done

.Lzero_rem_loop:
    movq $0, (%r15, %rax, 8)
    addq $1, %rax
    decq %rcx
    jnz .Lzero_rem_loop

.Lzero_done:
    # ------------------------------------------------------------------
    # Count occurrences: scalar loop unrolled ×8
    # ------------------------------------------------------------------
    movq %r12, %rcx                    # n
    shrq $3, %rcx                      # rcx = n / 8
    testq %rcx, %rcx
    jz .Lcount_remainder

.Lcount_main:
    # Process 8 consecutive data elements
    movq (%r13), %rax
    incq (%r15, %rax, 8)
    movq 8(%r13), %rax
    incq (%r15, %rax, 8)
    movq 16(%r13), %rax
    incq (%r15, %rax, 8)
    movq 24(%r13), %rax
    incq (%r15, %rax, 8)
    movq 32(%r13), %rax
    incq (%r15, %rax, 8)
    movq 40(%r13), %rax
    incq (%r15, %rax, 8)
    movq 48(%r13), %rax
    incq (%r15, %rax, 8)
    movq 56(%r13), %rax
    incq (%r15, %rax, 8)

    addq $64, %r13                     # advance data pointer by 8 elements (8 × 8 bytes)
    decq %rcx
    jnz .Lcount_main

.Lcount_remainder:
    movq %r12, %rcx
    andq $7, %rcx                      # rcx = n % 8
    testq %rcx, %rcx
    jz .Lcount_done

.Lcount_rem_loop:
    movq (%r13), %rax
    incq (%r15, %rax, 8)
    addq $8, %r13
    decq %rcx
    jnz .Lcount_rem_loop

.Lcount_done:
    # Avoid AVX-SSE transition penalty for caller
    vzeroupper

    # Epilogue: restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size histogram, .-histogram
