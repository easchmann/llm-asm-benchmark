.text
.globl popcount
.type popcount, @function

popcount:
    # args:
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    test %rdi, %rdi
    je .Ldone

    lea  (%rsi, %rdi, 8), %r9      # r9 = a + n*8 (end of a)

.Lmain_loop:
    # Check if we have at least 4 elements remaining
    # rsi + 32 <= r9  =>  rsi <= r9 - 32
    # Equivalent: r9 - rsi >= 32
    # We check: if rsi + 31 < r9, then less than 4 elements remain
    mov %rsi, %rcx
    add $31, %rcx
    cmp %r9, %rcx
    jb .Ltail        # if rsi + 31 < r9, i.e., less than 4 elements remain, go to tail

    # Process 4 elements at a time using YMM
    vmovdqu (%rsi), %ymm0

    # ymm1 = ymm0 >> 1
    vpsrlq $1, %ymm0, %ymm1
    # ymm2 = constant 0x5555555555555555 in all lanes
    vmovdqu .LC0, %ymm2
    # ymm1 = ymm1 & ymm2
    vpand %ymm2, %ymm1, %ymm1
    # ymm0 = ymm0 - ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    # ymm1 = ymm0 & 0x3333333333333333
    vmovdqu .LC1, %ymm2
    vpand %ymm2, %ymm0, %ymm1
    # ymm3 = ymm0 >> 2
    vpsrlq $2, %ymm0, %ymm3
    # ymm3 = ymm3 & 0x3333333333333333
    vpand %ymm2, %ymm3, %ymm3
    # ymm0 = ymm1 + ymm3
    vpaddd %ymm3, %ymm1, %ymm0

    # ymm1 = ymm0 >> 4
    vpsrlq $4, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm0 = ymm0 & 0x0F0F0F0F0F0F0F0F
    vmovdqu .LC2, %ymm2
    vpand %ymm2, %ymm0, %ymm0

    # ymm1 = ymm0 >> 8
    vpsrlq $8, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm1 = ymm0 >> 16
    vpsrlq $16, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm1 = ymm0 >> 32
    vpsrlq $32, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0

    # Store 4 x 64-bit results to counts
    vmovdqu %ymm0, (%rdx)

    add $32, %rsi
    add $32, %rdx
    cmp %r9, %rsi
    je .Ldone
    jmp .Lmain_loop

.Ltail:
    # Process remaining elements one by one
.Ltail_loop:
    cmp %r9, %rsi
    je .Ldone

    movq (%rsi), %rax
    # popcount of %rax
    movq %rax, %rbx
    shrq $1, %rbx
    andq $0x5555555555555555, %rbx
    subq %rbx, %rax

    movq %rax, %rbx
    andq $0x3333333333333333, %rbx
    shrq $2, %rax
    andq $0x3333333333333333, %rax
    addq %rax, %rbx

    shrq $4, %rax
    addq %rax, %rbx
    andq $0x0F0F0F0F0F0F0F0F, %rbx

    movq %rbx, %rax
    shrq $8, %rax
    addq %rax, %rbx
    movq %rbx, %rax
    shrq $16, %rax
    addq %rax, %rbx
    movq %rbx, %rax
    shrq $32, %rax
    addq %rax, %rbx
    andq $0x3F, %rbx

    movq %rbx, (%rdx)

    add $8, %rsi
    add $8, %rdx
    jmp .Ltail_loop

.Ldone:
    ret

.size popcount, .-popcount

.data
.align 32
.LC0:  # 0x5555555555555555 repeated 4 times (256 bits)
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.LC1:  # 0x3333333333333333 repeated 4 times
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.LC2:  # 0x0F0F0F0F0F0F0F0F repeated 4 times
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F

.section .note.GNU-stack,"",@progbits
