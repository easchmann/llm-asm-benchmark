.section .text
.globl popcount
.type popcount, @function
popcount:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)

    # Broadcast constant masks to YMM registers for vectorized popcount
    movabs $0x5555555555555555, %rax
    vpbroadcastq %rax, %ymm1            # mask1 = 0x5555...
    movabs $0x3333333333333333, %rax
    vpbroadcastq %rax, %ymm2            # mask2 = 0x3333...
    movabs $0x0F0F0F0F0F0F0F0F, %rax
    vpbroadcastq %rax, %ymm3            # mask3 = 0x0F0F...
    vpxor %ymm4, %ymm4, %ymm4           # zero register

    # Vector loop: process 4 elements per iteration (256 bits = 4 x 64-bit)
    mov %rdi, %rcx
    shr $2, %rcx                        # rcx = n / 4
    test %rcx, %rcx
    jz 1f                               # skip vector loop if n < 4

.p2align 4
0:  # Vector loop body
    vmovdqu (%rsi), %ymm0               # load 4 unsigned long values

    # Step 1: x = x - ((x >> 1) & 0x5555...)
    vpsrlq $1, %ymm0, %ymm5
    vpand %ymm1, %ymm5, %ymm5
    vpsubq %ymm5, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq $2, %ymm0, %ymm5
    vpand %ymm2, %ymm0, %ymm0
    vpand %ymm2, %ymm5, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    vpsrlq $4, %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpand %ymm3, %ymm0, %ymm0

    # Horizontal sum of bytes within each 64-bit lane (VPSADBW with zero)
    vpsadbw %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)               # store 4 popcount results

    add $32, %rsi                       # advance a by 4 elements (32 bytes)
    add $32, %rdx                       # advance counts by 4 elements
    dec %rcx
    jnz 0b

1:  # Scalar cleanup for remaining 1-3 elements
    mov %rdi, %rcx
    and $3, %rcx                        # rcx = n % 4
    test %rcx, %rcx
    jz 2f                               # no remainder

    # Load masks into GP registers for scalar SWAR algorithm
    mov $0x5555555555555555, %r8
    mov $0x3333333333333333, %r9
    mov $0x0F0F0F0F0F0F0F0F, %r10

.p2align 4
3:  # Scalar loop
    mov (%rsi), %rax                    # load element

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
    mov $0x0101010101010101, %rdi
    imul %rdi, %rax
    shr $56, %rax                       # popcount in low byte

    mov %rax, (%rdx)                    # store result

    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz 3b

2:  # End
    ret

.size popcount, .-popcount
