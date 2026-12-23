    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq %rbx
    # rdi = n, rsi = a, rdx = counts

    # Handle vectorized part when n >= 4
    cmp     $4, %rdi
    jl      .Lscalar

    # Broadcast constants
    vpbroadcastq  mask1(%rip), %ymm1   # 0x5555555555555555
    vpbroadcastq  mask2(%rip), %ymm2   # 0x3333333333333333
    vpbroadcastq  mask3(%rip), %ymm3   # 0x0f0f0f0f0f0f0f0f

.Lvector_loop:
    # Load 4 elements
    vmovdqu       (%rsi), %ymm0

    # Step1: x = x - ((x >> 1) & 0x5555...)
    vpsrlq        $1, %ymm0, %ymm4
    vpand         %ymm4, %ymm1, %ymm4
    vpsubq        %ymm4, %ymm0, %ymm0

    # Step2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq        $2, %ymm0, %ymm4
    vpand         %ymm4, %ymm2, %ymm4
    vpand         %ymm0, %ymm2, %ymm5
    vpaddq        %ymm5, %ymm4, %ymm0

    # Step3: x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq        $4, %ymm0, %ymm4
    vpaddq        %ymm4, %ymm0, %ymm0
    vpand         %ymm0, %ymm3, %ymm0

    # Horizontal sum of 8 bytes in each 64-bit lane -> popcount
    vpxor         %ymm6, %ymm6, %ymm6
    vpsadbw       %ymm6, %ymm0, %ymm0

    # Store the 4 counts
    vmovdqu       %ymm0, (%rdx)

    # Advance pointers and loop
    addq          $32, %rsi
    addq          $32, %rdx
    subq          $4, %rdi
    cmpq          $4, %rdi
    jge           .Lvector_loop

.Lscalar:
    testq         %rdi, %rdi
    jz            .Ldone

.Lscalar_loop:
    movq          (%rsi), %rax

    # Step1
    movq          %rax, %rbx
    shrq          $1, %rbx
    movq          $0x5555555555555555, %r8
    andq          %r8, %rbx
    subq          %rbx, %rax

    # Step2
    movq          %rax, %rbx
    shrq          $2, %rbx
    movq          $0x3333333333333333, %r9
    andq          %r9, %rbx
    andq          %r9, %rax
    addq          %rbx, %rax

    # Step3
    movq          %rax, %rbx
    shrq          $4, %rbx
    addq          %rbx, %rax
    movq          $0x0f0f0f0f0f0f0f0f, %r9
    andq          %r9, %rax

    # Multiply by 0x0101010101010101 and shift right 56
    movabsq       $0x0101010101010101, %r10
    imulq         %r10, %rax
    shrq          $56, %rax

    movq          %rax, (%rdx)

    addq          $8, %rsi
    addq          $8, %rdx
    decq          %rdi
    jnz           .Lscalar_loop

.Ldone:
    vzeroupper
    popq          %rbx
    ret

.size popcount, .-popcount

.section .rodata
.align 8
mask1:  .quad 0x5555555555555555
mask2:  .quad 0x3333333333333333
mask3:  .quad 0x0f0f0f0f0f0f0f0f
