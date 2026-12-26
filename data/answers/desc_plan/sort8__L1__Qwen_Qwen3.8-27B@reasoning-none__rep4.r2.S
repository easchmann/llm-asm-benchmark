.text
.globl sort8
.type sort8, @function

sort8:
    # Arguments:
    #   %rdi = n
    #   %rsi = a

    # Calculate number of groups: n / 8
    shrq $3, %rdi

    # If n is 0, we can return immediately (though problem says positive)
    testq %rdi, %rdi
    jz .Ldone

    # We use callee-saved registers for data to avoid clobbering caller-saved
    # registers that the caller might rely on (though in a leaf function, 
    # we could clobber caller-saved, it's safer to use callee-saved if we 
    # don't need the arguments anymore).
    # Actually, we can clobber caller-saved registers in a leaf function.
    # Let's use:
    #   %rax, %rcx, %rdx, %r8, %r9, %r10, %r11 for 7 elements
    #   %r12 for the 8th element (callee-saved, must save/restore)
    #   %r13 as temporary for swaps (callee-saved, must save/restore)

    pushq %r12
    pushq %r13

.Lloop:
    # Load 8 elements
    movq (%rsi), %rax       # v0
    movq 8(%rsi), %rcx      # v1
    movq 16(%rsi), %rdx     # v2
    movq 24(%rsi), %r8      # v3
    movq 32(%rsi), %r9      # v4
    movq 40(%rsi), %r10     # v5
    movq 48(%rsi), %r11     # v6
    movq 56(%rsi), %r12     # v7

    # --- Sort Network for 8 elements ---
    # We use compare and swap with jumps to avoid temporary register overhead 
    # in the common case where no swap is needed, or use cmov if we had more registers.
    # Given we only have one temp (%r13), using swap via temp is fine.
    
    # Helper macro-like pattern:
    # cmpq %reg2, %reg1
    # jbe .Lskip
    # movq %reg1, %r13
    # movq %reg2, %reg1
    # movq %r13, %reg2
    # .Lskip:

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    
    # Pair (0,1): %rax, %rcx
    cmpq %rcx, %rax
    jbe .Ls1a
    movq %rax, %r13
    movq %rcx, %rax
    movq %r13, %rcx
.Ls1a:
    
    # Pair (2,3): %rdx, %r8
    cmpq %r8, %rdx
    jbe .Ls1b
    movq %rdx, %r13
    movq %r8, %rdx
    movq %r13, %r8
.Ls1b:
    
    # Pair (4,5): %r9, %r10
    cmpq %r10, %r9
    jbe .Ls1c
    movq %r9, %r13
    movq %r10, %r9
    movq %r13, %r10
.Ls1c:
    
    # Pair (6,7): %r11, %r12
    cmpq %r12, %r11
    jbe .Ls1d
    movq %r11, %r13
    movq %r12, %r11
    movq %r13, %r12
.Ls1d:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    
    # Pair (0,2): %rax, %rdx
    cmpq %rdx, %rax
    jbe .Ls2a
    movq %rax, %r13
    movq %rdx, %rax
    movq %r13, %rdx
.Ls2a:
    
    # Pair (1,3): %rcx, %r8
    cmpq %r8, %rcx
    jbe .Ls2b
    movq %rcx, %r13
    movq %r8, %rcx
    movq %r13, %r8
.Ls2b:
    
    # Pair (4,6): %r9, %r11
    cmpq %r11, %r9
    jbe .Ls2c
    movq %r9, %r13
    movq %r11, %r9
    movq %r13, %r11
.Ls2c:
    
    # Pair (5,7): %r10, %r12
    cmpq %r12, %r10
    jbe .Ls2d
    movq %r10, %r13
    movq %r12, %r10
    movq %r13, %r12
.Ls2d:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    
    # Pair (0,4): %rax, %r9
    cmpq %r9, %rax
    jbe .Ls3a
    movq %rax, %r13
    movq %r9, %rax
    movq %r13, %r9
.Ls3a:
    
    # Pair (1,5): %rcx, %r10
    cmpq %r10, %rcx
    jbe .Ls3b
    movq %rcx, %r13
    movq %r10, %rcx
    movq %r13, %r10
.Ls3b:
    
    # Pair (2,6): %rdx, %r11
    cmpq %r11, %rdx
    jbe .Ls3c
    movq %rdx, %r13
    movq %r11, %rdx
    movq %r13, %r11
.Ls3c:
    
    # Pair (3,7): %r8, %r12
    cmpq %r12, %r8
    jbe .Ls3d
    movq %r8, %r13
    movq %r12, %r8
    movq %r13, %r12
.Ls3d:

    # Stage 4: (1,4), (2,5), (3,6)
    
    # Pair (1,4): %rcx, %r9
    cmpq %r9, %rcx
    jbe .Ls4a
    movq %rcx, %r13
    movq %r9, %rcx
    movq %r13, %r9
.Ls4a:
    
    # Pair (2,5): %rdx, %r10
    cmpq %r10, %rdx
    jbe .Ls4b
    movq %rdx, %r13
    movq %r10, %rdx
    movq %r13, %r10
.Ls4b:
    
    # Pair (3,6): %r8, %r11
    cmpq %r11, %r8
    jbe .Ls4c
    movq %r8, %r13
    movq %r11, %r8
    movq %r13, %r11
.Ls4c:

    # Stage 5: (2,4), (3,5)
    
    # Pair (2,4): %rdx, %r9
    cmpq %r9, %rdx
    jbe .Ls5a
    movq %rdx, %r13
    movq %r9, %rdx
    movq %r13, %r9
.Ls5a:
    
    # Pair (3,5): %r8, %r10
    cmpq %r10, %r8
    jbe .Ls5b
    movq %r8, %r13
    movq %r10, %r8
    movq %r13, %r10
.Ls5b:

    # Stage 6: (3,4)
    
    # Pair (3,4): %r8, %r9
    cmpq %r9, %r8
    jbe .Ls6a
    movq %r8, %r13
    movq %r9, %r8
    movq %r13, %r9
.Ls6a:

    # Store back
    movq %rax, (%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %r12, 56(%rsi)

    # Advance pointer and loop
    addq $64, %rsi
    decq %rdi
    jnz .Lloop

.Ldone:
    popq %r13
    popq %r12
    ret
