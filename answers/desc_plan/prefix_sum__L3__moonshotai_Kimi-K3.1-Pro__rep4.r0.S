.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # RCX = number of elements processed by the vector loop (n rounded down).
    movq    %rdi, %rcx
    andq    $-4, %rcx
    subq    %rcx, %rdi              # RDI = scalar tail count
    leaq    (%rsi,%rcx,8), %r8       # R8 = vector-loop end pointer

    vpxor   %ymm2, %ymm2, %ymm2      # Running sum, broadcast to all lanes
    vpxor   %ymm3, %ymm3, %ymm3      # Zero vector for blending

    cmpq    %r8, %rsi
    je      .Ltail_start

.Lvector_loop:
    vmovdqu (%rsi), %ymm0            # [x0, x1, x2, x3]

    vpslldq $8, %ymm0, %ymm1         # [0, x0, 0, x2]
    vpaddq  %ymm1, %ymm0, %ymm0      # [x0, x0+x1, x2, x2+x3]

    vpermq  $0x55, %ymm0, %ymm1      # Broadcast x0+x1
    vpblendd $0xf0, %ymm1, %ymm3, %ymm1
                                      # [0, 0, x0+x1, x0+x1]
    vpaddq  %ymm1, %ymm0, %ymm0      # Block-local prefix sums

    vpaddq  %ymm2, %ymm0, %ymm0      # Add preceding running sum
    vmovdqu %ymm0, (%rdx)

    vpermq  $0xff, %ymm0, %ymm2      # Broadcast the new running sum

    addq    $32, %rsi
    addq    $32, %rdx
    cmpq    %r8, %rsi
    jne     .Lvector_loop

.Ltail_start:
    vmovq   %xmm2, %rax              # Sum of all vector-processed elements
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
