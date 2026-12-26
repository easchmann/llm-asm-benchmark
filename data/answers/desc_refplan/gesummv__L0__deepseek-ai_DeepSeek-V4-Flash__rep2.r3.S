    .text
    .globl gesummv
gesummv:
    # Arguments:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    # Save pointers we need
    mov    %rsi, %r10          # A row pointer
    mov    %rdx, %r11          # B row pointer

    xor    %esi, %esi          # i = 0

.Lrow_loop:
    cmp    %rdi, %rsi
    jge    .Lend

    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vector loop count: rax = n & ~3
    mov    %rdi, %rax
    and    $-4, %rax

    xor    %edx, %edx          # j = 0

.Lvector_loop:
    cmp    %rax, %rdx
    jge    .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8, %rdx, 8), %ymm4

    # tmp += A_row[j..j+3] * x
    vmovupd (%r10, %rdx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y += B_row[j..j+3] * x
    vmovupd (%r11, %rdx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add    $4, %rdx
    jmp    .Lvector_loop

.Lvector_done:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2    # xmm2 = [a0+a2, a1+a3]
    vmovhlps %xmm2, %xmm2, %xmm4   # xmm4 = [a1+a3, a1+a3]
    vaddsd  %xmm4, %xmm2, %xmm2    # xmm2[0] = a0+a2+a1+a3

    # Reduce ymm3 to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3    # xmm3 = [b0+b2, b1+b3]
    vmovhlps %xmm3, %xmm3, %xmm4   # xmm4 = [b1+b3, b1+b3]
    vaddsd  %xmm4, %xmm3, %xmm3    # xmm3[0] = b0+b2+b1+b3

    # Scalar tail
.Lscalar_loop:
    cmp    %rdi, %rdx
    jge    .Lscalar_done

    movsd  (%r8, %rdx, 8), %xmm4    # x[j]
    movsd  (%r10, %rdx, 8), %xmm5   # A_row[j]
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm2
    movsd  (%r11, %rdx, 8), %xmm5   # B_row[j]
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm3
    inc    %rdx
    jmp    .Lscalar_loop

.Lscalar_done:
    # tmp[i] = sum_A
    movsd  %xmm2, (%rcx, %rsi, 8)

    # y[i] = alpha * sum_A + beta * sum_B
    movapd %xmm0, %xmm4
    mulsd  %xmm2, %xmm4
    mulsd  %xmm1, %xmm3
    addsd  %xmm4, %xmm3
    movsd  %xmm3, (%r9, %rsi, 8)

    # Advance row pointers by n*8 bytes
    mov    %rdi, %rax
    shl    $3, %rax
    add    %rax, %r10
    add    %rax, %r11

    inc    %rsi
    jmp    .Lrow_loop

.Lend:
    vzeroupper
    ret
