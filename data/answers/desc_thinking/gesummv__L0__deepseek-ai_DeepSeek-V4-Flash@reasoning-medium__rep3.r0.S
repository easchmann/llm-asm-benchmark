    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # A
    movq  %rdx, %r14          # B
    movq  %rcx, %r15          # tmp
    movq  %r8,  %rbx          # x
    movq  %r9,  %rbp          # y

    vmovapd %xmm0, %xmm14     # alpha
    vmovapd %xmm1, %xmm15     # beta

    xorl %r8d, %r8d           # i = 0
    xorl %r11d, %r11d         # row_offset = 0

    testq %r12, %r12
    jle   .Lend

.Louter:
    vxorpd %ymm4, %ymm4, %ymm4   # tmp accumulator
    vxorpd %ymm5, %ymm5, %ymm5   # y accumulator

    xorl    %r10d, %r10d         # j = 0
    leaq    -4(%r12), %r9        # n - 4
    cmpq    %r9, %r10
    jle     .Lvector

    jmp .Lvector_done

.Lvector:
    leaq (%r11,%r10), %rcx

    vmovupd (%r13,%rcx,8), %ymm6
    vmovupd (%rbx,%r10,8), %ymm8
    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmovupd (%r14,%rcx,8), %ymm7
    vmulpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq $4, %r10
    cmpq %r9, %r10
    jle  .Lvector

.Lvector_done:
    # horizontal sum of tmp accumulator
    vextractf128 $1, %ymm4, %xmm6
    vaddpd       %xmm6, %xmm4, %xmm4
    vunpckhpd    %xmm4, %xmm4, %xmm6
    vaddsd       %xmm6, %xmm4, %xmm4

    # horizontal sum of y accumulator
    vextractf128 $1, %ymm5, %xmm6
    vaddpd       %xmm6, %xmm5, %xmm5
    vunpckhpd    %xmm5, %xmm5, %xmm6
    vaddsd       %xmm6, %xmm5, %xmm5

    # scalar tail
    cmpq %r12, %r10
    jge  .Lcombine

.Ltail:
    leaq (%r11,%r10), %rcx

    vmovsd (%r13,%rcx,8), %xmm6
    vmovsd (%rbx,%r10,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    vmovsd (%r14,%rcx,8), %xmm6
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %r10
    cmpq %r12, %r10
    jl   .Ltail

.Lcombine:
    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm4, %xmm14, %xmm6
    vmulsd %xmm5, %xmm15, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6

    vmovsd %xmm4, (%r15,%r8,8)   # tmp[i] = tmp sum
    vmovsd %xmm6, (%rbp,%r8,8)   # y[i] = final result

    incq %r8
    addq %r12, %r11
    cmpq %r12, %r8
    jl   .Louter

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
