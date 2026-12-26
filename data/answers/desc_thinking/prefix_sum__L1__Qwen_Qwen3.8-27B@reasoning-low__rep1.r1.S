    .section .rodata
    .align 32
.Lmask1:
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0x10,0x11,0x12,0x13,0x14,0x15,0x16,0x17
.Lmask2:
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0x08,0x09,0x0A,0x0B,0x0C,0x0D,0x0E,0x0F
    .byte 0x08,0x09,0x0A,0x0B,0x0C,0x0D,0x0E,0x0F

    .section .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %r12        // n
    mov    %rsi, %r13        // a
    mov    %rdx, %r14        // out
    xor    %rax, %rax        // running sum = 0
    xor    %rbx, %rbx        // index = 0

    // Number of full 4-element blocks
    mov    %r12, %r15
    shr    $2, %r15

.Lmain_loop:
    test   %r15, %r15
    jz     .Ltail

    // Load 4 longs
    vmovdqu 0(%r13,%rbx,8), %ymm0

    // Intra-pair prefix: [a0, a0+a1, a2, a2+a3]
    vpshufb .Lmask1(%rip), %ymm0, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm0

    // Intra-block prefix: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpshufb .Lmask2(%rip), %ymm0, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm0

    // Add running sum to every element
    vpbroadcastq %rax, %ymm1
    vpaddd     %ymm1, %ymm0, %ymm0

    // Store 4 longs
    vmovdqu %ymm0, 0(%r14,%rbx,8)

    // New running sum = last element (element 3)
    vpextrq $3, %ymm0, %xmm0
    movq    %xmm0, %rax

    addq  $4, %rbx
    decq  %r15
    jmp   .Lmain_loop

.Ltail:
.Ltail_loop:
    cmpq   %rbx, %r12
    jge    .Ldone
    movq   (%r13,%rbx,8), %r15
    addq   %r15, %rax
    movq   %rax, 0(%r14,%rbx,8)
    incq   %rbx
    jmp    .Ltail_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size prefix_sum, .-prefix_sum
