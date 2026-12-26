# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts

.text
.globl popcount
.type popcount, @function

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

    # Check if n is zero (defensive, though spec says n >= 1)
    testq   %rdi, %rdi
    je      .Ldone

    # Load masks
    movq    $0x5555555555555555, %r8
    movq    $0x3333333333333333, %r9
    movq    $0x0F0F0F0F0F0F0F0F, %r10
    movq    $0x0101010101010101, %r11

.Lloop:
    # Load a[i]
    movq    (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    # tmp = (v >> 1) & 0x5555...
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    # We need both (v & 0x3333...) and ((v >> 2) & 0x3333...)
    # So we should save v before modifying it
    movq    %rax, %rcx          # rcx = v (before step 2 modification)
    andq    %r9, %rcx           # rcx = v & 0x3333...
    shrq    $2, %rax            # rax = v >> 2
    andq    %r9, %rax           # rax = (v >> 2) & 0x3333...
    addq    %rcx, %rax          # rax = (v & 0x3333...) + ((v >> 2) & 0x3333...)

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    movq    %rax, %rcx
    movq    %r11, %rax
    mulq    %rcx          # rdx:rax = rax * rcx, rax = low 64 bits
    shrq    $56, %rax     # top byte is the popcount

    # Store to counts[i]
    movq    %rax, (%rdx)

    # Advance pointers and decrement count
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi

    jne     .Lloop

.Ldone:
    ret

.size popcount, .-popcount
