# void popcount(long n, const unsigned long *a, long *counts)
#
# For every 64-bit element a[i], stores the number of set bits in counts[i].
#
# Strategy:
#  - Runtime-detect AVX2 (CPUID leaves 1/7 + XGETBV). If available, process
#    4 elements at a time with a vectorized SWAR (parallel bit count) trick:
#        x  = x - ((x >> 1) & 0x5555...)
#        x  = (x & 0x3333...) + ((x >> 2) & 0x3333...)
#        x  = (x + (x >> 4)) & 0x0f0f...
#    After this, each byte of a 64-bit lane holds the bit count of the
#    corresponding input byte; VPSADW (byte-diff vs. zero) sums the 8 bytes
#    of each 64-bit lane into the final popcount.
#  - Remainder and non-AVX2 machines use the same 64-bit SWAR algorithm in
#    scalar code (no POPCNT instruction, no calls).
#
    .text
    .globl popcount
    .type popcount, @function

popcount:
    push rbx
    push r12
    push r13
    push r14

    mov r12, rdi                 # r12 = n
    mov r13, rsi                 # r13 = a
    mov r14, rdx                 # r14 = counts

    # SWAR masks for the scalar path
    movabs r8,  0x5555555555555555
    movabs r9,  0x3333333333333333
    movabs r10, 0x0f0f0f0f0f0f0f0f
    movabs r11, 0x0101010101010101

    # ---- detect AVX2 ----
    # OSXSAVE (bit 27) and AVX (bit 28) in ECX of leaf 1
    mov eax, 1
    cpuid
    and ecx, 0x18000000
    cmp ecx, 0x18000000
    jne .Lscalar_setup
    # CPU must report leaf 7 exists
    cmp eax, 7
    jb .Lscalar_setup
    # OS must save/restore XMM and YMM state (XCR0 bits 1 and 2)
    xor ecx, ecx
    xgetbv
    and eax, 0x6
    cmp eax, 0x6
    jne .Lscalar_setup
    # AVX2 (bit 5 of EBX in leaf 7)
    mov eax, 7
    xor ecx, ecx
    cpuid
    test ebx, 0x20
    jz .Lscalar_setup

    # ---- AVX2 main loop: 4 elements per ymm ----
    vmovdqa ymm4, .LC_M55(%rip)
    vmovdqa ymm5, .LC_M33(%rip)
    vmovdqa ymm6, .LC_M0F(%rip)
    vpxor   ymm7, ymm7, ymm7     # zero for VPSADBW

    mov rbx, r12
    and r12, 3                   # r12 = n % 4 (remainder for scalar tail)
    shr rbx, 2                   # rbx = number of 4-element blocks
    test rbx, rbx
    jz .Lvzeroupper

.Lloop:
    vmovdqu ymm0, [r13]
    vpsrlq  ymm8, ymm0, 1
    vpand   ymm8, ymm8, ymm4
    vpsubq  ymm0, ymm0, ymm8
    vpsrlq  ymm8, ymm0, 2
    vpand   ymm8, ymm8, ymm5
    vpand   ymm0, ymm0, ymm5
    vpaddq  ymm0, ymm0, ymm8
    vpsrlq  ymm8, ymm0, 4
    vpaddq  ymm0, ymm0, ymm8
    vpand   ymm0, ymm0, ymm6
    vpsadbw ymm0, ymm0, ymm7     # per-64-bit-lane popcount
    vmovdqu [r14], ymm0

    vmovdqu ymm1, [r13+32]
    vpsrlq  ymm8, ymm1, 1
    vpand   ymm8, ymm8, ymm4
    vpsubq  ymm1, ymm1, ymm8
    vpsrlq  ymm8, ymm1, 2
    vpand   ymm8, ymm8, ymm5
    vpand   ymm1, ymm1, ymm5
    vpaddq  ymm1, ymm1, ymm8
    vpsrlq  ymm8, ymm1, 4
    vpaddq  ymm1, ymm1, ymm8
    vpand   ymm1, ymm1, ymm6
    vpsadbw ymm1, ymm1, ymm7
    vmovdqu [r14+32], ymm1

    vmovdqu ymm2, [r13+64]
    vpsrlq  ymm8, ymm2, 1
    vpand   ymm8, ymm8, ymm4
    vpsubq  ymm2, ymm2, ymm8
    vpsrlq  ymm8, ymm2, 2
    vpand   ymm8, ymm8, ymm5
    vpand   ymm2, ymm2, ymm5
    vpaddq  ymm2, ymm2, ymm8
    vpsrlq  ymm8, ymm2, 4
    vpaddq  ymm2, ymm2, ymm8
    vpand   ymm2, ymm2, ymm6
    vpsadbw ymm2, ymm2, ymm7
    vmovdqu [r14+64], ymm2

    vmovdqu ymm3, [r13+96]
    vpsrlq  ymm8, ymm3, 1
    vpand   ymm8, ymm8, ymm4
    vpsubq  ymm3, ymm3, ymm8
    vpsrlq  ymm8, ymm3, 2
    vpand   ymm8, ymm8, ymm5
    vpand   ymm3, ymm3, ymm5
    vpaddq  ymm3, ymm3, ymm8
    vpsrlq  ymm8, ymm3, 4
    vpaddq  ymm3, ymm3, ymm8
    vpand   ymm3, ymm3, ymm6
    vpsadbw ymm3, ymm3, ymm7
    vmovdqu [r14+96], ymm3

    add r13, 128
    add r14, 128
    dec rbx
    jnz .Lloop

.Lvzeroupper:
    vzeroupper

    # ---- scalar loop: handles remainder and non-AVX2 machines ----
.Lscalar_setup:
    mov rdi, r12                 # rdi = remaining element count
    test rdi, rdi
    jz .Lepilogue
.Lsc_loop:
    mov rax, [r13]
    mov rcx, rax
    shr rcx, 1
    and rcx, r8                  # (x >> 1) & 0x5555...
    sub rax, rcx                 # x - that
    mov rcx, rax
    and rcx, r9                  # low pairs
    shr rax, 2
    and rax, r9                  # high pairs
    add rax, rcx                 # nibble-pair counts
    mov rcx, rax
    shr rcx, 4
    add rax, rcx
    and rax, r10                 # byte counts (each 0..8)
    imul rax, r11                # multiply by 0x0101...01 to sum bytes
    shr rax, 56                  # top byte = total popcount (0..64)
    mov [r14], rax
    add r13, 8
    add r14, 8
    dec rdi
    jnz .Lsc_loop

.Lepilogue:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.LC_M55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
    .align 32
.LC_M33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
    .align 32
.LC_M0F:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
