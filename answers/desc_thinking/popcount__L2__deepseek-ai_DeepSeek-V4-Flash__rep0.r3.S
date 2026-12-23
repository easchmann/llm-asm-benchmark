    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    xor     %rcx, %rcx              # i = 0

.Lloop:
    movq    (%rsi,%rcx,8), %rax     # load a[i]

    # --- Popcount via SWAR (64-bit) ---
    movq    %rax, %r8
    shrq    $1, %r8
    movq    $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rax               # 2-bit counts

    movq    %rax, %r8
    shrq    $2, %r8
    movq    $0x3333333333333333, %r9
    andq    %r9, %r8
    andq    %r9, %rax
    addq    %r8, %rax               # 4-bit counts

    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movq    $0x0F0F0F0F0F0F0F0F, %r9
    andq    %r9, %rax               # 8-bit counts

    # Multiply by 0x0101010101010101 and take high byte
    movq    $0x0101010101010101, %r9
    imulq   %r9, %rax               # rax = sum bytes, result in bits 56-63
    shrq    $56, %rax               # final popcount

    movq    %rax, (%rdx,%rcx,8)     # counts[i] = result

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

    ret
    .size popcount, .-popcount
