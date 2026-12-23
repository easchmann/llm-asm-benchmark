    .section .rodata
    .align 8
.LC0:
    .quad 0x5555555555555555
.LC1:
    .quad 0x3333333333333333
.LC2:
    .quad 0x0F0F0F0F0F0F0F0F

    .text
    .globl popcount

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

.Loop:
    movq (%rsi), %rax               # x = a[i]

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq %rax, %rcx
    shrq $1, %rcx
    andq .LC0(%rip), %rcx
    subq %rcx, %rax

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq %rax, %rcx
    shrq $2, %rcx
    andq .LC1(%rip), %rcx
    andq .LC1(%rip), %rax
    addq %rcx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq .LC2(%rip), %rax

    # Step 4: x = x + (x >> 8)
    movq %rax, %rcx
    shrq $8, %rcx
    addq %rcx, %rax

    # Step 5: x = x + (x >> 16)
    movq %rax, %rcx
    shrq $16, %rcx
    addq %rcx, %rax

    # Step 6: x = x + (x >> 32)
    movq %rax, %rcx
    shrq $32, %rcx
    addq %rcx, %rax

    # Step 7: x = x & 0x7F  (7 bits to hold values 0..64)
    andq $0x7F, %rax

    # Store result
    movq %rax, (%rdx)

    # Advance to next element
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Loop

    ret
