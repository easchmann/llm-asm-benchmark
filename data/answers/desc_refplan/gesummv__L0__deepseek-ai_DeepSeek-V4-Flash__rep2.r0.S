    .text
    .globl gesummv
gesummv:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    # For row loop
    xor    %r10, %r10          # i = 0
    mov    %rdi, %r11          # save n for column loop bounds

    # Loop over rows
.Lrow_loop:
    cmp    %rdi, %r10
    jge    .Lend

    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # tmp_sum
    vxorpd %ymm3, %ymm3, %ymm3   # y_sum

    # Vector loop counter: rax = n & ~3
    mov    %rdi, %rax
    and    $-4, %rax

    # Prepare row pointers
    mov    %rsi, %r12            # A_row (avoid clobbering rsi)
    mov    %rdx, %r13            # B_row
    xor    %r14, %r14            # j = 0

.Lvector_loop:
    cmp    %rax, %r14
    jge    .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8, %r14, 8), %ymm4

    # tmp += A_row[j..j+3] * x
    vmovupd (%r12, %r14, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y += B_row[j..j+3] * x
    vmovupd (%r13, %r14, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add    $4, %r14
    jmp    .Lvector_loop

.Lvector_done:
    # Reduce ymm2 (tmp) and ymm3 (y) to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Scalar tail: for j from rax to n-1
.Lscalar_loop:
    cmp    %rdi, %r14
    jge    .Lscalar_done

    # Load x[j]
    movsd  (%r8, %r14, 8), %xmm4

    # tmp += A_row[j] * x[j]
    movsd  (%r12, %r14, 8), %xmm5
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm2

    # y += B_row[j] * x[j]
    movsd  (%r13, %r14, 8), %xmm5
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm3

    inc    %r14
    jmp    .Lscalar_loop

.Lscalar_done:
    # Store tmp[i]
    movsd  %xmm2, (%rcx, %r10, 8)

    # Compute y[i] = alpha * tmp_sum + beta * y_sum
    # Use xmm4 as temp for alpha * tmp_sum
    movapd %xmm0, %xmm4
    mulsd  %xmm2, %xmm4
    mulsd  %xmm1, %xmm3
    addsd  %xmm4, %xmm3
    movsd  %xmm3, (%r9, %r10, 8)

    # Advance row pointers
    mov    %rdi, %r15
    shl    $3, %r15            # n * 8
    add    %r15, %r12
    add    %r15, %r13

    # Preserve original pointers for next row
    mov    %r12, %rsi
    mov    %r13, %rdx

    inc    %r10
    jmp    .Lrow_loop

.Lend:
    vzeroupper
    ret
