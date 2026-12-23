    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack for possible 16-byte alignment

    # zero y[0..n-1]
    xor %eax, %eax
    test %rsi, %rsi
    jz .L_y_done
    xor %r10d, %r10d      # index
.L_zero_y:
    movsd %xmm0, (%r8,%r10,8)
    inc %r10
    cmp %rsi, %r10
    jl .L_zero_y
.L_y_done:

    # main loop over rows i = 0 .. m-1
    xor %r15, %r15        # i = 0
.L_row_loop:
    cmp %rdi, %r15
    jge .L_done

    # compute tmp[i] = dot(A[i], x)
    xor %r10d, %r10d      # j = 0
    xorpd %xmm0, %xmm0    # sum = 0.0
    mov %r15, %r11
    imul %rsi, %r11       # r11 = i*n
.L_dot_loop:
    cmp %rsi, %r10
    jge .L_dot_done
    movsd (%rdx,%r11,8), %xmm1
    mulsd (%rcx,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    inc %r10
    inc %r11
    jmp .L_dot_loop
.L_dot_done:
    movsd %xmm0, (%r9,%r15,8)    # tmp[i] = sum

    # update y[j] += A[i][j] * tmp[i]
    xor %r10d, %r10d      # j = 0
    mov %r15, %r11
    imul %rsi, %r11       # r11 = i*n
    movsd (%r9,%r15,8), %xmm2    # tmp_i
.L_update_loop:
    cmp %rsi, %r10
    jge .L_row_done
    movsd (%rdx,%r11,8), %xmm1
    mulsd %xmm2, %xmm1
    movsd (%r8,%r10,8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r8,%r10,8)
    inc %r10
    inc %r11
    jmp .L_update_loop
.L_row_done:
    inc %r15
    jmp .L_row_loop

.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size atax, .-atax
