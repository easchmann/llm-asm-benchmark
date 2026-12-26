.globl mvt
.type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    xor %r10, %r10          # i = 0
    mov %rdi, %r11          # r11 = n (keep original)
    mov %rdi, %rax
    and $-4, %rax           # rax = n & ~3 (vector length)

.Lrow_loop:
    cmp %r10, %rdi
    jle .Ldone              # if i >= n, done

    # Load y_2[i] into ymm3 (broadcast)
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # zero ymm2 accumulator for x1 dot product
    vxorpd %ymm2, %ymm2, %ymm2

    # ymm6 = ymm3, keeping a copy for initialization? Not needed; we will load per column.

    # Vector part
    xor %r11, %r11          # j = 0
    cmp $0, %rax
    je .Lscalar_tail        # if rax == 0 skip vector loop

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

.Lscalar_tail:
    # scalar part: j=r11 .. n
    vmovapd %ymm2, %ymm1    # keep copy of accumulator for reduction later
    vpermilpd $0b11, %ymm2, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    vpermilpd $0b10, %ymm2, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    # ymm2 now contains sum in all lanes, top lane also valid

    # Need scalar sum: extract lower double using vmovsd to xmm
    vmovsd %xmm2, %xmm0, %xmm0   # low 64 bits to xmm0

    vzeroupper                  # clear upper parts before scalar ops

    # scalar loop for tail
.Ltail_loop:
    cmp %r11, %rdi
    jle .Lrow_done

    # sum += A[i][j]*y_1[j]
    movsd (%r9, %r11, 8), %xmm4   # A[i][j]
    mulsd (%rcx, %r11, 8), %xmm4
    addsd %xmm4, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    movsd (%r9, %r11, 8), %xmm4
    mulsd (%r8, %r10, 8), %xmm4   # y_2[i]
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
