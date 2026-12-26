.globl popcount

popcount:
    movq    %rdi, %rcx              # rcx = n (loop counter)
    movq    %rsi, %r8              # r8 = a (input array)
    movq    %rdx, %r9              # r9 = counts (output array)
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0F0F0F0F0F0F0F0F, %rdx

.Lloop:
    movq    (%r8), %rax            # rax = a[i]

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rax, %rsi
    shrq    $1, %rsi
    andq    %r10, %rsi
    subq    %rsi, %rax

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rax, %rsi
    shrq    $2, %rsi
    andq    %r11, %rsi
    andq    %r11, %rax
    addq    %rsi, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rax, %rsi
    shrq    $4, %rsi
    addq    %rsi, %rax
    andq    %rdx, %rax

    # Step 4: Sum all 8 bytes (each 0-8) using 32-bit adds (zero-extend to rax)
    # 4a: combine bytes 4-7 into bytes 0-3
    movq    %rax, %rsi
    shrq    $32, %rsi
    addl    %esi, %eax

    # 4b: combine bytes 2-3 into bytes 0-1
    movl    %eax, %esi
    shrl    $16, %esi
    addl    %esi, %eax

    # 4c: combine byte 1 into byte 0
    movl    %eax, %esi
    shrl    $8, %esi
    addl    %esi, %eax

    movq    %rax, (%r9)           # store counts[i]

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lloop

    ret
