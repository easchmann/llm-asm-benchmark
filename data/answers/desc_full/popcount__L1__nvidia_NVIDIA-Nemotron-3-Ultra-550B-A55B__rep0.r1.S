.section .text
.globl popcount
.type popcount, @function
popcount:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)

    # Broadcast constant masks to XMM registers for vectorized popcount (2 elements per iter)
    movabs $0x5555555555555555, %rax
    movq %rax, %xmm1
    punpcklqdq %xmm1, %xmm1            # mask1 = 0x5555... in both 64-bit lanes

    movabs $0x3333333333333333, %rax
    movq %rax, %xmm2
    punpcklqdq %xmm2, %xmm2            # mask2 = 0x3333... in both lanes

    movabs $0x0F0F0F0F0F0F0F0F, %rax
    movq %rax, %xmm3
    punpcklqdq %xmm3, %xmm3            # mask3 = 0x0F0F... in both lanes

    pxor %xmm4, %xmm4                  # zero register

    # Vector loop: process 2 elements per iteration (128 bits = 2 x 64-bit)
    mov %rdi, %rcx
    shr $1, %rcx                       # rcx = n / 2
    test %rcx, %rcx
    jz .Lscalar                        # skip vector loop if n < 2

.p2align 4
.Lvector_loop:
    movdqu (%rsi), %xmm0               # load 2 unsigned long values

    # Step 1: x = x - ((x >> 1) & 0x5555...)
    movdqa %xmm0, %xmm5
    psrlq $1, %xmm5
    pand %xmm1, %xmm5
    psubq %xmm5, %xmm0

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movdqa %xmm0, %xmm5
    psrlq $2, %xmm5
    pand %xmm2, %xmm0
    pand %xmm2, %xmm5
    paddq %xmm5, %xmm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    movdqa %xmm0, %xmm5
    psrlq $4, %xmm5
    paddq %xmm5, %xmm0
    pand %xmm3, %xmm0

    # Horizontal sum of bytes within each 64-bit lane (PSADBW with zero)
    psadbw %xmm4, %xmm0

    movdqu %xmm0, (%rdx)               # store 2 popcount results

    add $16, %rsi                      # advance a by 2 elements (16 bytes)
    add $16, %rdx                      # advance counts by 2 elements
    dec %rcx
    jnz .Lvector_loop

.Lscalar:
    # Scalar cleanup for remaining element (n % 2)
    mov %rdi, %rcx
    and $1, %rcx                       # rcx = n % 2
    test %rcx, %rcx
    jz .Lend                           # no remainder

    # Load masks into GP registers for scalar SWAR algorithm
    mov $0x5555555555555555, %r8
    mov $0x3333333333333333, %r9
    mov $0x0F0F0F0F0F0F0F0F, %r10
    mov $0x0101010101010101, %r11

.Lscalar_loop:
    mov (%rsi), %rax                   # load element

    # Step 1
    mov %rax, %rdi
    shr $1, %rdi
    and %r8, %rdi
    sub %rdi, %rax

    # Step 2
    mov %rax, %rdi
    shr $2, %rdi
    and %r9, %rax
    and %r9, %rdi
    add %rdi, %rax

    # Step 3
    mov %rax, %rdi
    shr $4, %rdi
    add %rdi, %rax
    and %r10, %rax

    # Multiply to sum bytes
    imul %r11, %rax
    shr $56, %rax                      # popcount in low byte

    mov %rax, (%rdx)                   # store result

    # Only one iteration possible (rcx is 1), but keep structure
    dec %rcx
    jnz .Lscalar_loop

.Lend:
    ret

.size popcount, .-popcount
