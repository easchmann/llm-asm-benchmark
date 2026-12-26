    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
# System V ABI: rdi = n, rsi = a
# We process groups of 8 longs. For each group, sort the 8 elements
# in place using a comparison-exchange network for 8 elements.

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
    shrq    $3, %r12         # r12 = n/8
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

    # Sorting network for 8 elements (bitonic sort, ascending order)
    # Phase 1: Sort pairs in ascending order
    # (0,1)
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
    # Phase 2: Merge pairs into sorted groups of 4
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
    # (0,1)
    cmpq    %rcx, %rax
    jge     .Lc9
    xchgq   %rax, %rcx
.Lc9:
    # (2,3)
    cmpq    %r8, %rdx
    jge     .Lc10
    xchgq   %rdx, %r8
.Lc10:
    # (4,5)
    cmpq    %r10, %r9
    jge     .Lc11
    xchgq   %r9, %r10
.Lc11:
    # (6,7)
    cmpq    %r13, %r11
    jge     .Lc12
    xchgq   %r11, %r13
.Lc12:
    # Phase 3: Merge two sorted groups of 4 into one sorted group of 8
    # (0,4)
    cmpq    %r9, %rax
    jge     .Lc13
    xchgq   %rax, %r9
.Lc13:
    # (1,5)
    cmpq    %r10, %rcx
    jge     .Lc14
    xchgq   %rcx, %r10
.Lc14:
    # (2,6)
    cmpq    %r11, %rdx
    jge     .Lc15
    xchgq   %rdx, %r11
.Lc15:
    # (3,7)
    cmpq    %r13, %r8
    jge     .Lc16
    xchgq   %r8, %r13
.Lc16:
    # Final pass: sort each pair again to ensure full ordering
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
    # (0,2)
    cmpq    %rdx, %rax
    jge     .Lc21
    xchgq   %rax, %rdx
.Lc21:
    # (1,3)
    cmpq    %r8, %rcx
    jge     .Lc22
    xchgq   %rcx, %r8
.Lc22:
    # (4,6)
    cmpq    %r11, %r9
    jge     .Lc23
    xchgq   %r9, %r11
.Lc23:
    # (5,7)
    cmpq    %r13, %r10
    jge     .Lc24
    xchgq   %r10, %r13
.Lc24:
    # (0,1)
    cmpq    %rcx, %rax
    jge     .Lc25
    xchgq   %rax, %rcx
.Lc25:
    # (2,3)
    cmpq    %r8, %rdx
    jge     .Lc26
    xchgq   %rdx, %r8
.Lc26:
    # (4,5)
    cmpq    %r10, %r9
    jge     .Lc27
    xchgq   %r9, %r10
.Lc27:
    # (6,7)
    cmpq    %r13, %r11
    jge     .Lc28
    xchgq   %r11, %r13
.Lc28:
    # (0,4)
    cmpq    %r9, %rax
    jge     .Lc29
    xchgq   %rax, %r9
.Lc29:
    # (1,5)
    cmpq    %r10, %rcx
    jge     .Lc30
    xchgq   %rcx, %r10
.Lc30:
    # (2,6)
    cmpq    %r11, %rdx
    jge     .Lc31
    xchgq   %rdx, %r11
.Lc31:
    # (3,7)
    cmpq    %r13, %r8
    jge     .Lc32
    xchgq   %r8, %r13
.Lc32:
    # (0,2)
    cmpq    %rdx, %rax
    jge     .Lc33
    xchgq   %rax, %rdx
.Lc33:
    # (1,3)
    cmpq    %r8, %rcx
    jge     .Lc34
    xchgq   %rcx, %r8
.Lc34:
    # (4,6)
    cmpq    %r11, %r9
    jge     .Lc35
    xchgq   %r9, %r11
.Lc35:
    # (5,7)
    cmpq    %r13, %r10
    jge     .Lc36
    xchgq   %r10, %r13
.Lc36:
    # (0,1)
    cmpq    %rcx, %rax
    jge     .Lc37
    xchgq   %rax, %rcx
.Lc37:
    # (2,3)
    cmpq    %r8, %rdx
    jge     .Lc38
    xchgq   %rdx, %r8
.Lc38:
    # (4,5)
    cmpq    %r10, %r9
    jge     .Lc39
    xchgq   %r9, %r10
.Lc39:
    # (6,7)
    cmpq    %r13, %r11
    jge     .Lc40
    xchgq   %r11, %r13
.Lc40:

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
