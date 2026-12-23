.text
.globl popcount
popcount:
    xorl %ecx, %ecx            # i = 0
.Lloop:
    cmpq %rdi, %rcx            # i < n ?
    jge .Ldone
    movq (%rsi,%rcx,8), %rax   # load a[i]

    # popcount of %rax (64-bit) – standard bit‑counting method
    movq %rax, %r8
    shrq $1, %r8
    movabsq $0x5555555555555555, %r9
    andq %r9, %r8
    subq %r8, %rax             # x = x - ((x >> 1) & 0x55...)

    movq %rax, %r8
    movabsq $0x3333333333333333, %r9
    andq %r9, %r8
    shrq $2, %rax
    andq %r9, %rax
    addq %r8, %rax             # x = (x & 0x33...) + ((x >> 2) & 0x33...)

    movq %rax, %r8
    shrq $4, %rax
    addq %r8, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r9
    andq %r9, %rax             # x = (x + (x >> 4)) & 0x0F0F...

    movq %rax, %r8
    shrq $8, %r8
    addq %r8, %rax
    movq %rax, %r8
    shrq $16, %r8
    addq %r8, %rax
    movq %rax, %r8
    shrq $32, %r8
    addq %r8, %rax
    andq $0x7f, %rax           # final mask (0–64)

    movq %rax, (%rdx,%rcx,8)   # counts[i] = result
    incq %rcx
    jmp .Lloop
.Ldone:
    ret
