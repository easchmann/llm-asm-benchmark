    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone                  # if n <= 0, return

    # Process 4 elements at a time using AVX2
    xor     %eax, %eax              # i = 0
    mov     %rdi, %rcx
    shr     $2, %rcx                # number of 4-element groups
    je      .Lscalar_loop           # if fewer than 4 elements, go scalar

.Lvector_loop:
    # Load 4 unsigned longs (32 bytes)
    vmovdqu (%rsi,%rax,8), %ymm0    # a[i..i+3] into ymm0

    # Extract each 64-bit element and compute popcount
    vpextrq $0, %ymm0, %r8
    vpextrq $1, %ymm0, %r9
    vpextrq $2, %ymm0, %r10
    vpextrq $3, %ymm0, %r11

    popcnt  %r8, %r8
    popcnt  %r9, %r9
    popcnt  %r10, %r10
    popcnt  %r11, %r11

    vmovq   %r8, %xmm0
    vpinsrq $1, %r9, %xmm0, %xmm0
    vpinsrq $2, %r10, %xmm0, %xmm0
    vpinsrq $3, %r11, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx,%rax,8)   # store counts

    add     $4, %rax
    dec     %rcx
    jne     .Lvector_loop

.Lscalar_loop:
    # Handle remaining elements (r = n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx                # remainder
    je      .Ldone

.Lscalar_one:
    mov     (%rsi,%rax,8), %r8
    popcnt  %r8, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    dec     %rcx
    jne     .Lscalar_one

.Ldone:
    ret
    .size popcount, .-popcount
