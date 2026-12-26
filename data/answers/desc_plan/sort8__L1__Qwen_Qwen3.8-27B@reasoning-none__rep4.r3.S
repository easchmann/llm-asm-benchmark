    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Arguments:
    #   %rdi = n
    #   %rsi = a

    # Calculate number of groups: n / 8
    # n is guaranteed to be a positive multiple of 8
    shrq $3, %rdi

    # If n is 0, return immediately
    testq %rdi, %rdi
    jz .Ldone

    # Save callee-saved registers we will use
    # We use %r12 as the 8th data register.
    # We use %r13 as a temporary register for swaps.
    # We could also use stack, but registers are faster.
    pushq %r12
    pushq %r13

.Lloop:
    # Load 8 elements into registers
    # v0: %rax, v1: %rcx, v2: %rdx, v3: %r8, v4: %r9, v5: %r10, v6: %r11, v7: %r12
    movq (%rsi), %rax
    movq 8(%rsi), %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %r12

    # --- Sorting Network ---
    # We perform compare-exchange operations.
    # Pattern:
    #   CMPQ %reg2, %reg1
    #   JLE .Lskip    # If reg1 <= reg2, no swap needed (ascending order)
    #   MOVQ %reg1, %r13
    #   MOVQ %reg2, %reg1
    #   MOVQ %r13, %reg2
    # .Lskip:

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    
    # Pair (0,1): %rax, %rcx
    cmpq %rcx, %rax
    jle .Ls1a
    movq %rax, %r13
    movq %rcx, %rax
    movq %r13, %rcx
.Ls1a:
    
    # Pair (2,3): %rdx, %r8
    cmpq %r8, %rdx
    jle .Ls1b
    movq %rdx, %r13
    movq %r8, %rdx
    movq %r13, %r8
.Ls1b:
    
    # Pair (4,5): %r9, %r10
    cmpq %r10, %r9
    jle .Ls1c
    movq %r9, %r13
    movq %r10, %r9
    movq %r13, %r10
.Ls1c:
    
    # Pair (6,7): %r11, %r12
    cmpq %r12, %r11
    jle .Ls1d
    movq %r11, %r13
    movq %r12, %r11
    movq %r13, %r12
.Ls1d:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    
    # Pair (0,2): %rax, %rdx
    cmpq %rdx, %rax
    jle .Ls2a
    movq %rax, %r13
    movq %rdx, %rax
    movq %r13, %rdx
.Ls2a:
    
    # Pair (1,3): %rcx, %r8
    cmpq %r8, %rcx
    jle .Ls2b
    movq %rcx, %r13
    movq %r8, %rcx
    movq %r13, %r8
.Ls2b:
    
    # Pair (4,6): %r9, %r11
    cmpq %r11, %r9
    jle .Ls2c
    movq %r9, %r13
    movq %r11, %r9
    movq %r13, %r11
.Ls2c:
    
    # Pair (5,7): %r10, %r12
    cmpq %r12, %r10
    jle .Ls2d
    movq %r10, %r13
    movq %r12, %r10
    movq %r13, %r12
.Ls2d:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    
    # Pair (0,4): %rax, %r9
    cmpq %r9, %rax
    jle .Ls3a
    movq %rax, %r13
    movq %r9, %rax
    movq %r13, %r9
.Ls3a:
    
    # Pair (1,5): %rcx, %r10
    cmpq %r10, %rcx
    jle .Ls3b
    movq %rcx, %r13
    movq %r10, %rcx
    movq %r13, %r10
.Ls3b:
    
    # Pair (2,6): %rdx, %r11
    cmpq %r11, %rdx
    jle .Ls3c
    movq %rdx, %r13
    movq %r11, %rdx
    movq %r13, %r11
.Ls3c:
    
    # Pair (3,7): %r8, %r12
    cmpq %r12, %r8
    jle .Ls3d
    movq %r8, %r13
    movq %r12, %r8
    movq %r13, %r12
.Ls3d:

    # Stage 4: (1,4), (2,5), (3,6)
    
    # Pair (1,4): %rcx, %r9
    cmpq %r9, %rcx
    jle .Ls4a
    movq %rcx, %r13
    movq %r9, %rcx
    movq %r13, %r9
.Ls4a:
    
    # Pair (2,5): %rdx, %r10
    cmpq %r10, %rdx
    jle .Ls4b
    movq %rdx, %r13
    movq %r10, %rdx
    movq %r13, %r10
.Ls4b:
    
    # Pair (3,6): %r8, %r11
    cmpq %r11, %r8
    jle .Ls4c
    movq %r8, %r13
    movq %r11, %r8
    movq %r13, %r11
.Ls4c:

    # Stage 5: (2,4), (3,5)
    
    # Pair (2,4): %rdx, %r9
    cmpq %r9, %rdx
    jle .Ls5a
    movq %rdx, %r13
    movq %r9, %rdx
    movq %r13, %r9
.Ls5a:
    
    # Pair (3,5): %r8, %r10
    cmpq %r10, %r8
    jle .Ls5b
    movq %r8, %r13
    movq %r10, %r8
    movq %r13, %r10
.Ls5b:

    # Stage 6: (3,4)
    
    # Pair (3,4): %r8, %r9
    cmpq %r9, %r8
    jle .Ls6a
    movq %r8, %r13
    movq %r9, %r8
    movq %r13, %r9
.Ls6a:

    # Store back to memory
    movq %rax, (%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %r12, 56(%rsi)

    # Advance pointer to next group (8 * 8 = 64 bytes)
    addq $64, %rsi
    
    # Decrement group counter
    decq %rdi
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
