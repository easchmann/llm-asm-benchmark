# GNU assembler, AT&T syntax, x86-64 Linux
# void sort8(long n, long *a)
# Sort each group of 8 consecutive 64-bit integers in ascending order.

.text
.globl sort8
.type sort8, @function

sort8:
    # System V ABI:
    #   rdi = n
    #   rsi = a (pointer to array)
    #
    # We process n/8 groups. Each group has 8 elements = 64 bytes.

    push rbp
    mov rbp, rsi        # rbp = a pointer
    mov rcx, rdi        # rcx = n
    shr rcx, 3          # rcx = n/8

.Lsort8_loop:
    # Load 8 elements
    mov r12, [rbp]      # a[0]
    mov r13, [rbp+8]    # a[1]
    mov r14, [rbp+16]   # a[2]
    mov r15, [rbp+24]   # a[3]
    mov r8,  [rbp+32]   # a[4]
    mov r9,  [rbp+40]   # a[5]
    mov r10, [rbp+48]   # a[6]
    mov r11, [rbp+56]   # a[7]

    # Phase 1: Sort first 4 ascending, last 4 descending
    # First 4 ascending:
    # (0,2,1): r12, r14
    mov rax, r12
    cmp r12, r14
    cmovg r12, r14
    cmovl r14, rax
    # (1,3,1): r13, r15
    mov rax, r13
    cmp r13, r15
    cmovg r13, r15
    cmovl r15, rax
    # (0,1,1): r12, r13
    mov rax, r12
    cmp r12, r13
    cmovg r12, r13
    cmovl r13, rax
    # (2,3,1): r14, r15
    mov rax, r14
    cmp r14, r15
    cmovg r14, r15
    cmovl r15, rax
    # (1,2,1): r13, r14
    mov rax, r13
    cmp r13, r14
    cmovg r13, r14
    cmovl r14, rax

    # Last 4 descending:
    # (4,6,0): r8, r10
    mov rax, r8
    cmp r8, r10
    cmovl r8, r10
    cmovg r10, rax
    # (5,7,0): r9, r11
    mov rax, r9
    cmp r9, r11
    cmovl r9, r11
    cmovg r11, rax
    # (4,5,0): r8, r9
    mov rax, r8
    cmp r8, r9
    cmovl r8, r9
    cmovg r9, rax
    # (6,7,0): r10, r11
    mov rax, r10
    cmp r10, r11
    cmovl r10, r11
    cmovg r11, rax
    # (5,6,0): r9, r10
    mov rax, r9
    cmp r9, r10
    cmovl r9, r10
    cmovg r10, rax

    # Now r12<=r13<=r14<=r15 and r8>=r9>=r10>=r11
    # The combined sequence is bitonic (ascending then descending).

    # Phase 2: Merge
    # (0,4,1): r12, r8
    mov rax, r12
    cmp r12, r8
    cmovg r12, r8
    cmovl r8, rax
    # (1,5,1): r13, r9
    mov rax, r13
    cmp r13, r9
    cmovg r13, r9
    cmovl r9, rax
    # (2,6,1): r14, r10
    mov rax, r14
    cmp r14, r10
    cmovg r14, r10
    cmovl r10, rax
    # (3,7,1): r15, r11
    mov rax, r15
    cmp r15, r11
    cmovg r15, r11
    cmovl r11, rax

    # (0,2,1): r12, r14
    mov rax, r12
    cmp r12, r14
    cmovg r12, r14
    cmovl r14, rax
    # (1,3,1): r13, r15
    mov rax, r13
    cmp r13, r15
    cmovg r13, r15
    cmovl r15, rax
    # (4,6,1): r8, r10
    mov rax, r8
    cmp r8, r10
    cmovg r8, r10
    cmovl r10, rax
    # (5,7,1): r9, r11
    mov rax, r9
    cmp r9, r11
    cmovg r9, r11
    cmovl r11, rax

    # (0,1,1): r12, r13
    mov rax, r12
    cmp r12, r13
    cmovg r12, r13
    cmovl r13, rax
    # (2,3,1): r14, r15
    mov rax, r14
    cmp r14, r15
    cmovg r14, r15
    cmovl r15, rax
    # (4,5,1): r8, r9
    mov rax, r8
    cmp r8, r9
    cmovg r8, r9
    cmovl r9, rax
    # (6,7,1): r10, r11
    mov rax, r10
    cmp r10, r11
    cmovg r10, r11
    cmovl r11, rax

    # Store back
    mov [rbp], r12
    mov [rbp+8], r13
    mov [rbp+16], r14
    mov [rbp+24], r15
    mov [rbp+32], r8
    mov [rbp+40], r9
    mov [rbp+48], r10
    mov [rbp+56], r11

    # Next group
    add rbp, 64
    dec rcx
    jnz .Lsort8_loop

    pop rbp
    ret

.size sort8, .-sort8
