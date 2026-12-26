.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # -------- first loop: x1[i] += sum_j A[i*n+j]*y_1[j] --------
    xor %r10, %r10            # i = 0
.Lloop1_i:
    cmp %rdi, %r10
    jge .Lloop1_end

    mov %r10, %r11
    imul %rdi, %r11            # r11 = i*n
    lea (%r9,%r11,8), %r11     # r11 = &A[i*n]

    movsd (%rsi,%r10,8), %xmm0 # xmm0 = x1[i]

    xor %rax, %rax             # j = 0
.Lloop1_j:
    cmp %rdi, %rax
    jge .Lloop1_j_end

    movsd (%r11,%rax,8), %xmm1
    mulsd (%rcx,%rax,8), %xmm1
    addsd %xmm1, %xmm0

    inc %rax
    jmp .Lloop1_j
.Lloop1_j_end:

    movsd %xmm0, (%rsi,%r10,8)

    inc %r10
    jmp .Lloop1_i
.Lloop1_end:

    # -------- second loop: x2[i] += sum_j A[j*n+i]*y_2[j] --------
    xor %r10, %r10            # i = 0
.Lloop2_i:
    cmp %rdi, %r10
    jge .Lloop2_end

    movsd (%rdx,%r10,8), %xmm0 # xmm0 = x2[i]

    mov %r10, %rax             # offset = i  (represents j*n+i)
    xor %r11, %r11             # j = 0
.Lloop2_j:
    cmp %rdi, %r11
    jge .Lloop2_j_end

    movsd (%r9,%rax,8), %xmm1
    mulsd (%r8,%r11,8), %xmm1
    addsd %xmm1, %xmm0

    add %rdi, %rax             # offset += n
    inc %r11
    jmp .Lloop2_j
.Lloop2_j_end:

    movsd %xmm0, (%rdx,%r10,8)

    inc %r10
    jmp .Lloop2_i
.Lloop2_end:

    ret
.size mvt, .-mvt
