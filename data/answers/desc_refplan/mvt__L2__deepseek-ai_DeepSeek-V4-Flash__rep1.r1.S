.globl mvt
.type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    xor %r10, %r10          # i = 0
    mov %rdi, %rax
    and $-4, %rax           # rax = n & ~3 (vector length)

.Lrow_loop:
    cmp %r10, %rdi
    jle .Ldone              # if i >= n, done

    # Load y_2[i] into ymm3 (broadcast)
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # zero ymm2 accumulator for x1 dot product
    vxorpd %ymm2, %ymm2, %ymm2

    # Vector part
    xor %r11, %r11          # j = 0
    cmp $0, %rax
    je .Lscalar_start       # if rax == 0 skip vector loop

.Lvector_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%r9, %r11, 8), %ymm4
    # Load y_1[j..j+3] into ymm5
    vmovupd (%rcx, %r11, 8), %ymm5
    # ymm2 += A * y_1
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmulpd %ymm3, %ymm4, %ymm5
    vmovupd (%rdx, %r11, 8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %r11, 8)

    add $4, %r11
    cmp %r11, %rax
    jg .Lvector_loop

.Lscalar_start:
    # Reduce ymm2 to scalar in xmm0
    vpermilpd $0b11, %ymm2, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2    # lanes 0+2, 1+3
    vpermilpd $0b10, %ymm2, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2    # lanes 0+1, upper duplicated
    vmovsd %xmm2, %xmm0, %xmm0    # low 64 bits -> xmm0

    vzeroupper                    # clear upper before scalar ops

    # Scalar tail
.Ltail_loop:
    cmp %r11, %rdi
    jle .Lrow_done

    # sum += A[i][j]*y_1[j]
    movsd (%r9, %r11, 8), %xmm4
    mulsd (%rcx, %r11, 8), %xmm4
    addsd %xmm4, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    movsd (%r9, %r11, 8), %xmm4
    mulsd (%r8, %r10, 8), %xmm4
    addsd (%rdx, %r11, 8), %xmm4
    movsd %xmm4, (%rdx, %r11, 8)

    inc %r11
    jmp .Ltail_loop

.Lrow_done:
    # x1[i] += sum
    addsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)

    # advance row pointer by n*8
    lea (%r9, %rdi, 8), %r9
    inc %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
.size mvt, .-mvt
