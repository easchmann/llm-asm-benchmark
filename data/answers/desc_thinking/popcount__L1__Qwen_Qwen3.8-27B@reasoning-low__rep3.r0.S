    .section .rodata
    .align 32
m55:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
m33:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
m0f:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
ones:
    .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # All are caller-saved; scratch: rax, rcx, r8, r9, ymm0-2

    # Compute vector portion (largest multiple of 4 <= n)
    mov rax, rdi
    shr rax, 2
    shl rax, 2

    # Scalar remainder count
    mov r8, rdi
    sub r8, rax              # r8 = n % 4

    # Vector loop counter
    mov rcx, rax
    shr rcx, 2               # rcx = n / 4

    .align 4
vec_loop:
    vmovdqu ymm0, [rsi]

    # Step 1: n - ((n >> 1) & 0x5555555555555555)
    vmovdqu ymm1, ymm0
    vpsrlq  ymm1, 1
    vpand   ymm1, [rip + m55]
    vpsubq  ymm0, ymm1

    # Step 2: (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
    vmovdqu ymm1, ymm0
    vpand   ymm1, [rip + m33]
    vpsrlq  ymm0, 2
    vpand   ymm0, [rip + m33]
    vpaddq  ymm0, ymm1

    # Step 3: (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
    vmovdqu ymm1, ymm0
    vpsrlq  ymm1, 4
    vpaddq  ymm0, ymm1
    vpand   ymm0, [rip + m0f]

    # Sum 8 bytes per 64-bit lane -> 4 x 16-bit via pmaddubsw with 1s
    vpmaddubsw ymm1, ymm0, [rip + ones]

    # Horizontal reduction: 4 x 16-bit -> 1 per 64-bit lane
    vmovdqu ymm2, ymm1
    vpsrlq  ymm2, 32
    vpaddw  ymm1, ymm2

    vmovdqu ymm2, ymm1
    vpsrlq  ymm2, 16
    vpaddw  ymm1, ymm2

    vpsrlq  ymm1, 48         # final count in low 16 bits of each 64-bit lane

    vmovdqu [rdx], ymm1

    add rsi, 32
    add rdx, 32
    dec rcx
    jnz vec_loop

    # Scalar remainder
    .align 4
scalar_loop:
    mov rax, [rsi]

    # SWAR popcount on rax
    mov r9, rax
    shr r9, 1
    and r9, 0x5555555555555555
    sub rax, r9

    mov r9, rax
    and r9, 0x3333333333333333
    shr rax, 2
    and rax, 0x3333333333333333
    add rax, r9

    mov r9, rax
    shr r9, 4
    add rax, r9
    and rax, 0x0F0F0F0F0F0F0F0F

    mul rax, 0x0101010101010101
    shr rax, 56

    mov [rdx], rax
    add rsi, 8
    add rdx, 8
    dec r8
    jnz scalar_loop

    vzeroupper
    ret

    .size popcount, .-popcount
