    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    cmp $4, %rdi
    jl .Ltail_scalar

    vmovdqa .Lconst_table(%rip), %ymm8
    vmovdqa .Lconst_low_mask(%rip), %ymm12
    vpxor %ymm13, %ymm13, %ymm13

.Lvector_loop:
    vmovdqu (%rsi), %ymm0
    vpsrlw $4, %ymm0, %ymm1
    vpand %ymm12, %ymm0, %ymm0
    vpand %ymm12, %ymm1, %ymm1
    vpshufb %ymm0, %ymm8, %ymm0
    vpshufb %ymm1, %ymm8, %ymm1
    vpaddb %ymm1, %ymm0, %ymm0
    vpsadbw %ymm13, %ymm0, %ymm2
    vmovdqu %ymm2, (%rdx)
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lvector_loop

.Ltail_scalar:
    test %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax
    movq %rax, %rcx
    shr $1, %rcx
    movabs $0x5555555555555555, %r8
    and %r8, %rcx
    sub %rcx, %rax
    movq %rax, %rcx
    movabs $0x3333333333333333, %r8
    and %r8, %rcx
    shr $2, %rax
    and %r8, %rax
    add %rcx, %rax
    movq %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
    and %r8, %rax
    movabs $0x0101010101010101, %r8
    imul %r8, %rax
    shr $56, %rax
    movq %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lconst_table:
    # 16-entry nibble popcount table, one per 128-bit lane
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.Lconst_low_mask:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
