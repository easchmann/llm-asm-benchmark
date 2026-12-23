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

    # Use only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # xmm0-xmm15 are all caller-saved.

    # Save pointers we need across loops:
    # r10 = A row pointer (advances)
    # r11 = B row pointer (advances)
    # We will keep n in rdi (caller-saved), but we need to use rdi as loop bound.
    # We also need tmp pointer (rcx), x pointer (r8), y pointer (r9).
    # These will be clobbered in loops? No, they are used as base addresses.

    mov    %rsi, %r10          # A row pointer
    mov    %rdx, %r11          # B row pointer

    xor    %esi, %esi          # i = 0 (use rsi as row index)

.Lrow_loop:
    cmp    %rdi, %rsi
    jge    .Lend

    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # sum for A*tmp
    vxorpd %ymm3, %ymm3, %ymm3   # sum for B*y

    # Vector loop count: rax = n & ~3
    mov    %rdi, %rax
    and    $-4, %rax

    # j = 0 (use rdx as j? But rdx is B pointer — saved in r11)
    xor    %edx, %edx           # j = 0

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
    # Reduce ymm2 (tmp sum) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3 (y sum) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Scalar tail: while (j < n)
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
    # tmp[i] = scalar_tmp_sum
    movsd  %xmm2, (%rcx, %rsi, 8)

    # y[i] = alpha * tmp_sum + beta * y_sum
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
