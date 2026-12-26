.globl gesummv
gesummv:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Moves and setup
    mov     %rdi, %r15          # r15 = n
    mov     %r8,  %r14          # r14 = x base pointer
    mov     %rsi, %r12          # r12 = A (will be updated per row)
    mov     %rdx, %r13          # r13 = B
    mov     %r9,  %r9           # r9  = y (base)

    # Compute row stride = n * 8
    mov     %r15, %rax
    shl     $3, %rax            # rax = n * 8 (row stride in bytes)

    # External loop counter i = 0
    xor     %r10d, %r10d        # i = 0

outer_loop:
    # if (i >= n) goto done
    cmp     %r15, %r10
    jge     done

    # Compute row offset = i * row_stride
    mov     %r10, %r11
    imul    %rax, %r11          # r11 = i * row_stride

    # Pointers to current row of A and B
    lea     (%r12,%r11), %rsi   # A_row = A + i*row_stride
    lea     (%r13,%r11), %rdx   # B_row = B + i*row_stride

    # Pointers to tmp[i] and y[i]
    lea     (%rcx,%r10,8), %rdi # tmp_i
    lea     (%r9,%r10,8), %r8   # y_i

    # Zero accumulators (ymm2 for tmp, ymm3 for y)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Inner loop counter j = 0
    xor     %ebx, %ebx          # j = 0

    # Vector loop: process 4 elements at a time
    mov     %r15, %r11
    shr     $2, %r11            # r11 = n / 4 (vector count)
    test    %r11, %r11
    jz      scalar_loop

vector_loop:
    # Load x[j..j+3]
    vmovupd (%r14,%rbx,8), %ymm4

    # Load A[i][j..j+3] and multiply + add
    vmovupd (%rsi,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Load B[i][j..j+3] and multiply + add
    vmovupd (%rdx,%rbx,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    add     $4, %ebx            # j += 4
    dec     %r11
    jnz     vector_loop

scalar_loop:
    # Remainder: process n % 4 elements (0..3)
    mov     %r15, %r11
    and     $3, %r11            # r11 = n & 3 (remainder count)
    test    %r11, %r11
    jz      reduce

scalar_loop_body:
    # Load x[j]
    movsd   (%r14,%rbx,8), %xmm4
    # Load A[i][j]
    movsd   (%rsi,%rbx,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2        # accumulate in low lane of ymm2

    # Load B[i][j]
    movsd   (%rdx,%rbx,8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3

    inc     %ebx                # j++
    dec     %r11
    jnz     scalar_loop_body

reduce:
    # Horizontal sum of ymm2 (4 doubles) -> tmp[i]
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm7
    vaddsd  %xmm7, %xmm2, %xmm8    # xmm8 = sum of tmp

    # Horizontal sum of ymm3 (4 doubles) -> y[i]
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm7
    vaddsd  %xmm7, %xmm3, %xmm9    # xmm9 = sum of y (before alpha/beta)

    # Store tmp[i]
    movsd   %xmm8, (%rdi)

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    mulsd   %xmm0, %xmm8        # alpha * tmp[i]
    mulsd   %xmm1, %xmm9        # beta * y[i]
    addsd   %xmm9, %xmm8        # alpha*tmp + beta*y
    movsd   %xmm8, (%r8)        # store result to y[i]

    # Increment i and loop
    inc     %r10
    jmp     outer_loop

done:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
