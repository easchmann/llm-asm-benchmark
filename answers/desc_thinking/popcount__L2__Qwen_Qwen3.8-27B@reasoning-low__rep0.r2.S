    .text
    .globl popcount
    .type  popcount, @function

popcount:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %rbx        # rbx = n
    mov    %rsi, %r12        # r12 = a
    mov    %rdx, %r13        # r13 = counts

    # Load SIMD constants
    lea    .Llut(%rip), %r14
    vmovdqa 0(%r14),     %ymm4   # popcount LUT (4-bit -> 0..4)
    vmovdqa 256(%r14),   %ymm5   # 0x0F mask
    vmovdqa 512(%r14),   %ymm6   # all 1s bytes (for vpmaddubsw)
    vmovdqa 768(%r14),   %ymm7   # 0x0001 each word (for vpmaddwd)
    vmovdqa 1024(%r14),  %ymm3   # 0x00000000FFFFFFFF (final mask)

    # Split n into full groups of 4 and remainder
    mov    %rbx, %r15
    and    $3, %r15            # r15 = n % 4
    and    $~3, %rbx           # rbx = n & ~3
    shr    $2, %rbx            # rbx = number of 4-element iterations

    mov    %r12, %rax          # rax = a pointer
    mov    %r13, %rcx          # rcx = counts pointer

    # Main loop: process 4 x 64-bit per iteration
.Lmain:
    test   %rbx, %rbx
    jle    .Lremainder

    vmovdqu    0(%rax), %ymm0          # load 4 x u64
    vpand      %ymm5, %ymm0, %ymm1     # low nibbles
    vpshufb    %ymm4, %ymm1, %ymm1     # popcount of low nibbles
    vpsrlq     $4, %ymm0, %ymm2        # shift right by 4 per 64-bit lane
    vpand      %ymm5, %ymm2, %ymm2     # isolate high nibbles
    vpshufb    %ymm4, %ymm2, %ymm2     # popcount of high nibbles
    vpaddd     %ymm2, %ymm1, %ymm1     # byte-wise popcount (0-8)

    vpmaddubsw %ymm6, %ymm1, %ymm2     # 32 bytes -> 16 x i16 (0-16)
    vpmaddwd   %ymm7, %ymm2, %ymm0     # 16 x i16 -> 8 x i32 (0-32)
    vpshufd    $0xB1, %ymm0, %ymm0     # swap adjacent dwords
    vpaddd     %ymm0, %ymm0, %ymm0     # [pc0,pc0,pc1,pc1 | pc2,pc2,pc3,pc3]
    vpshufd    $0x50, %ymm0, %ymm0     # [pc0,pc0,pc1,pc1 | pc2,pc2,pc3,pc3]
    vpand      %ymm3, %ymm0, %ymm0     # [pc0,0,pc1,0 | pc2,0,pc3,0]

    vmovdqu    %ymm0, 0(%rcx)          # store 4 x i64

    addq   $32, %rax
    addq   $32, %rcx
    decq   %rbx
    jmp    .Lmain

    # Remainder: 0-3 elements, one at a time
.Lremainder:
    test   %r15, %r15
    jle    .Ldone

.Lrem_loop:
    test   %r15, %r15
    jle    .Ldone

    vmovq        0(%rax), %xmm0     # load 64-bit, zero-extend to XMM
    vpbroadcastq %xmm0, %ymm0       # broadcast to all 4 lanes of YMM

    vpand      %ymm5, %ymm0, %ymm1
    vpshufb    %ymm4, %ymm1, %ymm1
    vpsrlq     $4, %ymm0, %ymm2
    vpand      %ymm5, %ymm2, %ymm2
    vpshufb    %ymm4, %ymm2, %ymm2
    vpaddd     %ymm2, %ymm1, %ymm1
    vpmaddubsw %ymm6, %ymm1, %ymm2
    vpmaddwd   %ymm7, %ymm2, %ymm0
    vpshufd    $0xB1, %ymm0, %ymm0
    vpaddd     %ymm0, %ymm0, %ymm0
    vpshufd    $0x50, %ymm0, %ymm0
    vpand      %ymm3, %ymm0, %ymm0

    movq       %xmm0, 0(%rcx)       # store lower 64 bits

    addq   $8, %rax
    addq   $8, %rcx
    decq   %r15
    jmp    .Lrem_loop

.Ldone:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 64
.Llut:
    # Popcount LUT: 16 x 16 bytes = 256 bytes
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    # 0x0F mask (256 bytes)
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    # All 1s bytes (256 bytes) for vpmaddubsw
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1
    # 0x0001 in each 16-bit word (256 bytes) for vpmaddwd
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    # 0x00000000FFFFFFFF pattern (256 bytes)
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
