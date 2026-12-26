    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V ABI:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12          # r12 = n

    # ================================================================
    # PART 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # ================================================================
    mov  %r9,  %r13          # r13 = A (running row pointer)
    mov  %rsi, %r14          # r14 = x1 (running pointer)
    xor  %r15, %r15          # r15 = i (row counter)

.Lp1_outer:
    mov  %rcx, %rax          # rax = y_1 pointer (reset each row)
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator

    # Main 256-bit loop (4 doubles per iteration)
    mov  %r12, %r11
    shr  $2, %r11            # r11 = n / 4

.Lp1_inner:
    vmovapd (%r13), %ymm1
    vmulpd  (%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r13
    addq    $32, %rax
    dec     %r11
    jnz     .Lp1_inner

    # Scalar tail (n % 4 remaining elements)
    mov  %r12, %r11
    and  $3, %r11

.Lp1_tail:
    jz    .Lp1_reduce
    vmovapd (%r13), %xmm1
    vmulpd  (%rax), %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    addq    $8, %r13
    addq    $8, %rax
    dec     %r11
    jmp     .Lp1_tail

.Lp1_reduce:
    # Horizontal sum of ymm0: [a,b,c,d] -> a+b+c+d
    vextractf128 $1, %ymm0, %ymm1   # xmm1 = [c, d]
    addpd        %xmm1, %xmm0       # xmm0 = [a+c, b+d]
    movhlps      %xmm0, %xmm1       # xmm1[0] = b+d
    addsd        %xmm1, %xmm0       # xmm0[0] = a+b+c+d

    # x1[i] += result
    movsd   (%r14), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14)

    addq  $8, %r14           # advance x1 pointer
    inc   %r15
    cmp   %r12, %r15
    jne   .Lp1_outer

    # ================================================================
    # PART 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Equivalent: for each row j, x2 += y_2[j] * A[j, :]
    # ================================================================
    mov  %r9,  %r13          # r13 = A (running row pointer)
    mov  %r8,  %r15          # r15 = y_2 pointer
    xor  %rax, %rax          # rax = j (row counter)

.Lp2_outer:
    vbroadcastsd (%r15), %ymm0   # ymm0 = [y2[j], y2[j], y2[j], y2[j]]
    addq   $8, %r15

    mov  %rdx, %r14          # r14 = x2 pointer (reset to x2[0] each j)

    # Main 256-bit loop (4 doubles per iteration)
    mov  %r12, %r11
    shr  $2, %r11            # r11 = n / 4

.Lp2_inner:
    vmulpd   (%r13), %ymm0, %ymm1    # ymm1 = y2[j] * A[j*n + i .. i+3]
    vaddpd   (%r14), %ymm1, %ymm2    # ymm2 = x2[i..i+3] + ymm1
    vmovapd  %ymm2, (%r14)           # store back to x2
    addq     $32, %r13
    addq     $32, %r14
    dec      %r11
    jnz      .Lp2_inner

    # Scalar tail (n % 4 remaining elements)
    mov  %r12, %r11
    and  $3, %r11

.Lp2_tail:
    jz    .Lp2_done
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1         # xmm1[0] = A[j*n+i] * y2[j]
    movsd   (%r14), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    dec     %r11
    jmp     .Lp2_tail

.Lp2_done:
    inc  %rax
    cmp  %r12, %rax
    jne  .Lp2_outer

    # Epilogue
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    ret

    .size mvt, .-mvt
