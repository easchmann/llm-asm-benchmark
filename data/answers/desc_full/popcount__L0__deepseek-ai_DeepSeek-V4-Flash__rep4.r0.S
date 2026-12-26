    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Function arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Simple scalar loop version - works for all sizes
    xor     r8, r8              # i = 0

.Lloop:
    cmp     r8, rdi             # i < n?
    jge     .Ldone

    mov     rax, [rsi + r8*8]   # v = a[i]
    xor     ecx, ecx            # c = 0

.Lcount:
    test    rax, rax
    jz      .Lstore
    lea     r9, [rax - 1]       # v-1
    and     rax, r9             # v &= v-1
    inc     rcx
    jmp     .Lcount

.Lstore:
    mov     [rdx + r8*8], rcx   # counts[i] = c
    inc     r8
    jmp     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
