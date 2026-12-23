.section .text
.global popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    # Save counts and a because RDX is clobbered by div
    mov %rdx, %r8          # r8 = counts
    mov %rsi, %r9          # r9 = a
    mov %rdi, %rax         # rax = n
    xor %rdx, %rdx         # rdx = 0 for div
    mov $4, %rcx           # divisor = 4
    div %rcx               # rax = n/4, rdx = n%4
    mov %rax, %rcx         # rcx = chunk count
    # rdx = rem
    mov %r9, %rsi          # rsi = a pointer
    mov %r8, %rdi          # rdi = counts pointer
    # Now: rcx=chunks, rsi=a, rdi=counts, rdx=rem
    # r8,r9,r10,r11 free for extracted values

    test %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovdqu (%rsi), %ymm0          # load 4 elements (32 bytes)
    # extract low 128 bits (elements 0,1)
    vextracti128 $0, %ymm0, %xmm0
    # extract high 128 bits (elements 2,3)
    vextracti128 $1, %ymm0, %xmm1

    # process xmm0 -> r8, r9
    vmovq %xmm0, %r8
    vpunpckhqdq %xmm0, %xmm0, %xmm0
    vmovq %xmm0, %r9

    # process xmm1 -> r10, r11
    vmovq %xmm1, %r10
    vpunpckhqdq %xmm1, %xmm1, %xmm1
    vmovq %xmm1, %r11

    # popcnt
    popcnt %r8, %r8
    popcnt %r9, %r9
    popcnt %r10, %r10
    popcnt %r11, %r11

    # store results
    mov %r8, (%rdi)
    mov %r9, 8(%rdi)
    mov %r10, 16(%rdi)
    mov %r11, 24(%rdi)

    add $32, %rsi
    add $32, %rdi
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    test %rdx, %rdx
    jz .Lend
    mov (%rsi), %rax
    popcnt %rax, %rax
    mov %rax, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rdx
    jnz .Lremainder

.Lend:
    ret
