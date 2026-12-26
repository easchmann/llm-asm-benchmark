    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq %rbx
    movq %rdi, %rbx          # rbx = n

    xorl %r10d, %r10d        # i = 0

.Lrow_loop:
    cmpq %rbx, %r10          # i < n ?
    jae .Ldone

    # Clear ymm2, broadcast y_2[i] into ymm3
    vxorps %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8, %r10, 8), %ymm3   # y_2[i]

    # Vector part
    movq %rbx, %rax
    andq $-4, %rax           # rax = n & ~3
    xorl %r11d, %r11d        # j = 0

.Lvec_loop:
    cmpq %rax, %r11          # j < rax ?
    jae .Lvec_done

    vmovupd (%r9, %r11, 8), %ymm4    # A[i][j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5       # A * y_1
    vaddpd %ymm5, %ymm2, %ymm2       # accumulate

    vmulpd %ymm3, %ymm4, %ymm5       # A * y_2[i]
    vmovupd (%rdx, %r11, 8), %ymm4
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx, %r11, 8)

    addq $4, %r11
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum in xmm0
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    # Extract lower 64-bit from xmm2 to xmm0
    vmovq %xmm2, %rax
    vmovq %rax, %xmm0        # now xmm0 has the scalar sum

    # Scalar part for tail columns
.Lscalar_loop:
    cmpq %rbx, %r11          # j < n ?
    jae .Lscalar_done

    movsd (%r9, %r11, 8), %xmm4
    movsd (%rcx, %r11, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0

    movsd (%r9, %r11, 8), %xmm4
    mulsd %xmm3, %xmm4       # A * y_2[i] (low 64-bit)
    addsd (%rdx, %r11, 8), %xmm4
    movsd %xmm4, (%rdx, %r11, 8)

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    addsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)

    # Advance row pointer
    imulq $8, %rbx, %rax
    addq %rax, %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
    .size mvt, .-mvt
