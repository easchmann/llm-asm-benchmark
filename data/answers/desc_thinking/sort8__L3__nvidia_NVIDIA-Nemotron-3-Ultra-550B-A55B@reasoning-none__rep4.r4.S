.section .text
.global sort8
.type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements of 'a' into ascending order, in place.
# n is a positive multiple of 8.
# System V AMD64 ABI: n in RDI, a in RSI.
# Uses scalar sorting network with caller-saved registers only.
# Clobbers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, RFLAGS.
# Preserves: RBX, RBP, R12-R15 (callee-saved registers).

sort8:
    # Save callee-saved registers RBX (base) and R12 (temp)
    pushq   %rbx
    pushq   %r12
    
    # Arguments: n in RDI, a in RSI
    movq    %rdi, %r11        # R11 = group counter (n/8)
    movq    %rsi, %rbx        # RBX = base pointer
    shrq    $3, %r11          # R11 = n/8
    testq   %r11, %r11
    jz      .Ldone            # if zero groups, exit

.Lgroup_loop:
    # Load 8 elements into caller-saved registers
    movq    (%rbx), %rax          # a[0]
    movq    8(%rbx), %rcx         # a[1]
    movq    16(%rbx), %rdx        # a[2]
    movq    24(%rbx), %rsi        # a[3]
    movq    32(%rbx), %rdi        # a[4]
    movq    40(%rbx), %r8         # a[5]
    movq    48(%rbx), %r9         # a[6]
    movq    56(%rbx), %r10        # a[7]
    # R12 is free for temp

    # Sorting network for 8 elements (0..7 in RAX,RCX,RDX,RSI,RDI,R8,R9,R10)
    # Compare-swap macro using R12 as temp:
    #   cmpq REG_B, REG_A
    #   movq REG_A, %r12
    #   cmovg REG_B, REG_A
    #   cmovg %r12, REG_B

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rcx, %rax
    movq    %rax, %r12
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx
    cmpq    %rsi, %rdx
    movq    %rdx, %r12
    cmovg   %rsi, %rdx
    cmovg   %r12, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r12
    cmovg   %r8, %rdi
    cmovg   %r12, %r8
    cmpq    %r10, %r9
    movq    %r9, %r12
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdx, %rax
    movq    %rax, %r12
    cmovg   %rdx, %rax
    cmovg   %r12, %rdx
    cmpq    %rsi, %rcx
    movq    %rcx, %r12
    cmovg   %rsi, %rcx
    cmovg   %r12, %rsi
    cmpq    %r9, %rdi
    movq    %rdi, %r12
    cmovg   %r9, %rdi
    cmovg   %r12, %r9
    cmpq    %r10, %r8
    movq    %r8, %r12
    cmovg   %r10, %r8
    cmovg   %r12, %r10

    # Step 3: (1,2), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    cmpq    %r9, %r8
    movq    %r8, %r12
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rdi, %rax
    movq    %rax, %r12
    cmovg   %rdi, %rax
    cmovg   %r12, %rdi
    cmpq    %r8, %rcx
    movq    %rcx, %r12
    cmovg   %r8, %rcx
    cmovg   %r12, %r8
    cmpq    %r9, %rdx
    movq    %rdx, %r12
    cmovg   %r9, %rdx
    cmovg   %r12, %r9
    cmpq    %r10, %rsi
    movq    %rsi, %r12
    cmovg   %r10, %rsi
    cmovg   %r12, %r10

    # Step 5: (2,4), (3,5)
    cmpq    %rdi, %rdx
    movq    %rdx, %r12
    cmovg   %rdi, %rdx
    cmovg   %r12, %rdi
    cmpq    %r8, %rsi
    movq    %rsi, %r12
    cmovg   %r8, %rsi
    cmovg   %r12, %r8

    # Step 6: (1,2), (3,4), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    cmpq    %rdi, %rsi
    movq    %rsi, %r12
    cmovg   %rdi, %rsi
    cmovg   %r12, %rdi
    cmpq    %r8, %r9
    movq    %r9, %r12
    cmovg   %r8, %r9
    cmovg   %r12, %r8

    # Step 7: (2,3), (4,5)
    cmpq    %rsi, %rdx
    movq    %rdx, %r12
    cmovg   %rsi, %rdx
    cmovg   %r12, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r12
    cmovg   %r8, %rdi
    cmovg   %r12, %r8

    # Step 8: (3,4)
    cmpq    %rdi, %rsi
    movq    %rsi, %r12
    cmovg   %rdi, %rsi
    cmovg   %r12, %rdi

    # Store sorted values back to memory
    movq    %rax, (%rbx)
    movq    %rcx, 8(%rbx)
    movq    %rdx, 16(%rbx)
    movq    %rsi, 24(%rbx)
    movq    %rdi, 32(%rbx)
    movq    %r8, 40(%rbx)
    movq    %r9, 48(%rbx)
    movq    %r10, 56(%rbx)

    # Next group
    addq    $64, %rbx
    decq    %r11
    jnz     .Lgroup_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
