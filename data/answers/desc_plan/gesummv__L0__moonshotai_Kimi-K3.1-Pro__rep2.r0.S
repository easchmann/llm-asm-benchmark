.text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve alpha and beta while XMM0/XMM1 become accumulators.
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # current A row
    movq    %rdx, %r14          # current B row
    movq    %r8,  %r15          # x
    movq    %rcx, %rbx          # &tmp[i]
    movq    %r9,  %rbp          # &y[i]

    leaq    0(,%rdi,8), %rsi     # matrix row stride: 8*n
    movq    %rdi, %rdx
    andq    $-4, %rdx            # n4 = n rounded down to a multiple of 4
                                   # RDI remains the row counter

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0  # A/x partial sums
    vxorpd  %ymm1, %ymm1, %ymm1  # B/x partial sums
    xorl    %r10d, %r10d         # j = 0

.Lvector_test:
    cmpq    %rdx, %r10
    jae     .Lreduce

    vmovupd (%r15,%r10,8), %ymm2
    vmovupd (%r13,%r10,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%r14,%r10,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $4, %r10
    jmp     .Lvector_test

.Lreduce:
    # Add the high and low 128-bit halves, then the two 64-bit lanes.
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Ltail_test:
    cmpq    %r12, %r10
    jae     .Lstore_row

    vmovsd  (%r15,%r10,8), %xmm2

    vmovsd  (%r13,%r10,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  (%r14,%r10,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    incq    %r10
    jmp     .Ltail_test

.Lstore_row:
    vmovsd  %xmm0, (%rbx)        # tmp[i] = A/x dot product
    vmulsd  %xmm8, %xmm0, %xmm0  # alpha * tmp[i]
    vmulsd  %xmm9, %xmm1, %xmm1  # beta * B/x dot product
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)

    addq    %rsi, %r13           # next A row
    addq    %rsi, %r14           # next B row
    addq    $8, %rbx
    addq    $8, %rbp

    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gesummv, .-gesummv

.section .note.GNU-stack,"",@progbits
