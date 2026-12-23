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
    vmovdqa 0(%r14),   %ymm6   # popcount LUT (4-bit -> 0..4)
    vmovdqa 256(%r14), %ymm7   # 0x0F mask
    vmovdqa 512(%r14), %ymm5   # 0x01 (for vpmaddubsw)
    vmovdqa 768(%r14), %ymm4   # 0x00010001 (for vpmaddwd)

    # Split n into full groups of 4 and remainder
    mov    %rbx, %r14
    and    $3, %r14            # r14 = n % 4
    and    $~3, %rbx           # rbx = n & ~3
    shr    $2, %rbx            # rbx = number of 4-element iterations

    mov    %r12, %rax          # rax = a pointer
    mov    %r13, %rcx          # rcx = counts pointer

    # Main loop: process 4 x 64-bit per iteration
.Lmain:
    test   %rbx, %rbx
    jle    .Lremainder

    vmovdqu  0(%rax), %ymm0        # load 4 x u64
    vpand    %ymm7, %ymm0, %ymm1   # low nibbles
    vpshufb  %ymm6, %ymm1, %ymm1   # popcount of low nibbles
    vpsrlb   $4, %ymm0, %ymm2      # high nibbles
    vpshufb  %ymm6, %ymm2, %ymm2   # popcount of high nibbles
    vpaddd   %ymm2, %ymm1, %ymm1   # byte-wise popcount (0-8)

    vpmaddubsw %ymm5, %ymm1, %ymm2 # 8 bytes -> 4 x i16 (0-16)
    vpmaddwd   %ymm4, %ymm2, %ymm3 # 4 x i16 -> 2 x i32 (0-32)
    vpermq     $0x3210, %ymm3, %ymm2 # swap 32-bit pairs
    vpaddd     %ymm3, %ymm2, %ymm3   # sum: both i32 slots = total (0-64)
    vpmovzxdq  %ymm3, %ymm0          # zero-extend low i32 -> i64

    vmovdqu    %ymm0, 0(%rcx)       # store 4 x i64

    addq   $32, %rax
    addq   $32, %rcx
    decq   %rbx
    jmp    .Lmain

    # Remainder: 0-3 elements, one at a time
.Lremainder:
    test   %r14, %r14
    jle    .Ldone

    mov    %r14, %r15

.Lrem_loop:
    test   %r15, %r15
    jle    .Ldone

    vmovq        0(%rax), %xmm0     # load 64-bit, zero-extend
    vpbroadcastq %xmm0, %ymm0       # broadcast to all 4 lanes

    vpand   %ymm7, %ymm0, %ymm1
    vpshufb %ymm6, %ymm1, %ymm1
    vpsrlb  $4, %ymm0, %ymm2
    vpshufb %ymm6, %ymm2, %ymm2
    vpaddd  %ymm2, %ymm1, %ymm1
    vpmaddubsw %ymm5, %ymm1, %ymm2
    vpmaddwd   %ymm4, %ymm2, %ymm3
    vpermq    $0x3210, %ymm3, %ymm2
    vpaddd    %ymm3, %ymm2, %ymm3
    vpmovzxdq %ymm3, %ymm0

    vmovq  %ymm0, 0(%rcx)           # store lower 64 bits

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
    # Popcount LUT: [0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4] repeated 16 times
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
    # 0x01 ones (256 bytes)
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
    # 0x00010001 pattern (128 x 16-bit values of 1)
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
    .word 1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0
