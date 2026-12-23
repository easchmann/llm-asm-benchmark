    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function
    .code32?

# void sort8(long n, long *a)
# System V ABI: rdi = n, rsi = a
# We process groups of 8 longs. For each group, sort the 8 elements
# in place using a sorting network or bitonic sort for 8 elements.

sort8:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # rdi = n, rsi = a
    movq    %rsi, %rbx       # rbx = pointer to array
    movq    %rdi, %r12       # r12 = n (total number of elements)

    # Number of groups = n / 8
    sarq    $3, %r12         # r12 = n/8
    jz      .Ldone           # if n == 0, done (though problem says n is positive multiple of 8)

.Lgroup_loop:
    # Sort 8 consecutive elements starting at %rbx
    # Load 8 long values
    movq    (%rbx),       %rax     # a[0]
    movq    8(%rbx),      %rcx     # a[1]
    movq    16(%rbx),     %rdx     # a[2]
    movq    24(%rbx),     %r8      # a[3]
    movq    32(%rbx),     %r9      # a[4]
    movq    40(%rbx),     %r10     # a[5]
    movq    48(%rbx),     %r11     # a[6]
    movq    56(%rbx),     %r13     # a[7]

    # Sort network for 8 elements (bitonic sort or custom)
    # We'll use a comparison-exchange network for 8 elements.
    # A well-known 8-element sorting network has 19 comparators.
    # Let's use the bitonic sort network for 8 elements.
    # 
    # Bitonic sort for 8 elements:
    # Phase 1 (size 2): compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    #   min to low, max to high
    # Phase 2 (size 4): 
    #   Compare-exchange (0,2), (1,3), (4,6), (5,7)
    #   Then compare-exchange (0,4), (1,5), (2,6), (3,7)
    # Phase 3 (size 8):
    #   Compare-exchange (0,4), (1,5), (2,6), (3,7)
    #   Then compare-exchange (0,2), (1,3), (4,6), (5,7)
    #   Then compare-exchange (0,1), (2,3), (4,5), (6,7)
    
    # Actually, let me use a known 8-element sorting network.
    # Here's one from Knuth or similar:
    
    # I'll use the following network (19 comparators):
    # Using indices 0-7 corresponding to rax, rcx, rdx, r8, r9, r10, r11, r13

    # Helper macro for compare-exchange:
    # If a > b, swap a and b
    
    # Comparator: (0,1) - min at 0, max at 1
    cmpq    %rcx, %rax
    jge     .Lc1
    xchgq   %rax, %rcx
.Lc1:
    # (2,3)
    cmpq    %r8, %rdx
    jge     .Lc2
    xchgq   %rdx, %r8
.Lc2:
    # (4,5)
    cmpq    %r10, %r9
    jge     .Lc3
    xchgq   %r9, %r10
.Lc3:
    # (6,7)
    cmpq    %r13, %r11
    jge     .Lc4
    xchgq   %r11, %r13
.Lc4:
    # (0,2)
    cmpq    %rdx, %rax
    jge     .Lc5
    xchgq   %rax, %rdx
.Lc5:
    # (1,3)
    cmpq    %r8, %rcx
    jge     .Lc6
    xchgq   %rcx, %r8
.Lc6:
    # (4,6)
    cmpq    %r11, %r9
    jge     .Lc7
    xchgq   %r9, %r11
.Lc7:
    # (5,7)
    cmpq    %r13, %r10
    jge     .Lc8
    xchgq   %r10, %r13
.Lc8:
    # (0,4)
    cmpq    %r9, %rax
    jge     .Lc9
    xchgq   %rax, %r9
.Lc9:
    # (1,5)
    cmpq    %r10, %rcx
    jge     .Lc10
    xchgq   %rcx, %r10
.Lc10:
    # (2,6)
    cmpq    %r11, %rdx
    jge     .Lc11
    xchgq   %rdx, %r11
.Lc11:
    # (3,7)
    cmpq    %r13, %r8
    jge     .Lc12
    xchgq   %r8, %r13
.Lc12:
    # (0,2)
    cmpq    %rdx, %rax
    jge     .Lc13
    xchgq   %rax, %rdx
.Lc13:
    # (1,3)
    cmpq    %r8, %rcx
    jge     .Lc14
    xchgq   %rcx, %r8
.Lc14:
    # (4,6)
    cmpq    %r11, %r9
    jge     .Lc15
    xchgq   %r9, %r11
.Lc15:
    # (5,7)
    cmpq    %r13, %r10
    jge     .Lc16
    xchgq   %r10, %r13
.Lc16:
    # (0,1)
    cmpq    %rcx, %rax
    jge     .Lc17
    xchgq   %rax, %rcx
.Lc17:
    # (2,3)
    cmpq    %r8, %rdx
    jge     .Lc18
    xchgq   %rdx, %r8
.Lc18:
    # (4,5)
    cmpq    %r10, %r9
    jge     .Lc19
    xchgq   %r9, %r10
.Lc19:
    # (6,7)
    cmpq    %r13, %r11
    jge     .Lc20
    xchgq   %r11, %r13
.Lc20:

    # Store sorted values back
    movq    %rax,    (%rbx)
    movq    %rcx,    8(%rbx)
    movq    %rdx,    16(%rbx)
    movq    %r8,     24(%rbx)
    movq    %r9,     32(%rbx)
    movq    %r10,    40(%rbx)
    movq    %r11,    48(%rbx)
    movq    %r13,    56(%rbx)

    # Advance to next group
    addq    $64, %rbx
    decq    %r12
    jne     .Lgroup_loop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
