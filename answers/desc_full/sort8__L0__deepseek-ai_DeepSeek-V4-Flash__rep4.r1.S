    .text
    .globl sort8
sort8:
    # sort8(long n, long *a)
    # rdi = n, rsi = a

    # Process each block of 8 longs
    xorl    %eax, %eax              # offset = 0 (byte offset into array)

.Lloop:
    cmpq    %rdi, %rax              # compare offset (bytes) with n (elements)
    jge     .Ldone                  # if offset >= n*8, done
    # Note: offset is in bytes, n is in elements, so we need to compare offset/8 with n
    # Actually, let me use a different counter approach

    # Use rcx as element counter
    xorl    %ecx, %ecx              # element index = 0

.Lblock_loop:
    cmpq    %rcx, %rdi              # if element_index >= n, done
    jle     .Ldone

    # Process block at a[rcx]
    # Load 8 longs from a[rcx] into registers
    movq    (%rsi, %rcx, 8), %r8    # v[0]
    movq    8(%rsi, %rcx, 8), %r9   # v[1]
    movq    16(%rsi, %rcx, 8), %r10 # v[2]
    movq    24(%rsi, %rcx, 8), %r11 # v[3]
    movq    32(%rsi, %rcx, 8), %r12 # v[4]
    movq    40(%rsi, %rcx, 8), %r13 # v[5]
    movq    48(%rsi, %rcx, 8), %r14 # v[6]
    movq    56(%rsi, %rcx, 8), %r15 # v[7]

    # --- Comparator 0: (0,1)
    cmpq    %r9, %r8
    jle     .Lc1
    xchgq   %r8, %r9
.Lc1:
    # --- Comparator 1: (2,3)
    cmpq    %r11, %r10
    jle     .Lc2
    xchgq   %r10, %r11
.Lc2:
    # --- Comparator 2: (4,5)
    cmpq    %r13, %r12
    jle     .Lc3
    xchgq   %r12, %r13
.Lc3:
    # --- Comparator 3: (6,7)
    cmpq    %r15, %r14
    jle     .Lc4
    xchgq   %r14, %r15
.Lc4:
    # --- Comparator 4: (0,2)
    cmpq    %r10, %r8
    jle     .Lc5
    xchgq   %r8, %r10
.Lc5:
    # --- Comparator 5: (1,3)
    cmpq    %r11, %r9
    jle     .Lc6
    xchgq   %r9, %r11
.Lc6:
    # --- Comparator 6: (4,6)
    cmpq    %r14, %r12
    jle     .Lc7
    xchgq   %r12, %r14
.Lc7:
    # --- Comparator 7: (5,7)
    cmpq    %r15, %r13
    jle     .Lc8
    xchgq   %r13, %r15
.Lc8:
    # --- Comparator 8: (1,2)
    cmpq    %r10, %r9
    jle     .Lc9
    xchgq   %r9, %r10
.Lc9:
    # --- Comparator 9: (5,6)
    cmpq    %r14, %r13
    jle     .Lc10
    xchgq   %r13, %r14
.Lc10:
    # --- Comparator 10: (0,4)
    cmpq    %r12, %r8
    jle     .Lc11
    xchgq   %r8, %r12
.Lc11:
    # --- Comparator 11: (3,7)
    cmpq    %r15, %r11
    jle     .Lc12
    xchgq   %r11, %r15
.Lc12:
    # --- Comparator 12: (1,5)
    cmpq    %r13, %r9
    jle     .Lc13
    xchgq   %r9, %r13
.Lc13:
    # --- Comparator 13: (2,6)
    cmpq    %r14, %r10
    jle     .Lc14
    xchgq   %r10, %r14
.Lc14:
    # --- Comparator 14: (1,4)
    cmpq    %r12, %r9
    jle     .Lc15
    xchgq   %r9, %r12
.Lc15:
    # --- Comparator 15: (3,6)
    cmpq    %r14, %r11
    jle     .Lc16
    xchgq   %r11, %r14
.Lc16:
    # --- Comparator 16: (2,4)
    cmpq    %r12, %r10
    jle     .Lc17
    xchgq   %r10, %r12
.Lc17:
    # --- Comparator 17: (3,5)
    cmpq    %r13, %r11
    jle     .Lc18
    xchgq   %r11, %r13
.Lc18:
    # --- Comparator 18: (3,4)
    cmpq    %r12, %r11
    jle     .Lc19
    xchgq   %r11, %r12
.Lc19:

    # Store results back
    movq    %r8,  (%rsi, %rcx, 8)
    movq    %r9,  8(%rsi, %rcx, 8)
    movq    %r10, 16(%rsi, %rcx, 8)
    movq    %r11, 24(%rsi, %rcx, 8)
    movq    %r12, 32(%rsi, %rcx, 8)
    movq    %r13, 40(%rsi, %rcx, 8)
    movq    %r14, 48(%rsi, %rcx, 8)
    movq    %r15, 56(%rsi, %rcx, 8)

    # Advance to next block
    addq    $8, %rcx
    jmp     .Lblock_loop

.Ldone:
    ret
