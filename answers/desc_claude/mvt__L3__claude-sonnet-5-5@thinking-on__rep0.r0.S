    .text
    .globl mvt
    .type mvt, @function
mvt:
    test    %rdi, %rdi
    jle     .Ldone

    # Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    mov     %r9, %r10
    xor     %eax, %eax
.L1row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r11d, %r11d
.L1vec:
    lea     4(%r11), %r9
    cmp     %rdi, %r9
    jg      .L1red
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r11
    jmp     .L1vec
.L1red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.L1tail:
    cmp     %rdi, %r11
    jge     .L1end
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    jmp     .L1tail
.L1end:
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .L1row

    # Part 2: x2[j] += A[i*n+j] * y_2[i]
    # r9 was clobbered; recompute the row pointer from the end of A:
    # r10 now points one past the last row, so rewind by n*n*8.
    mov     %rdi, %r9
    imul    %rdi, %r9
    shl     $3, %r9
    sub     %r9, %r10
    xor     %eax, %eax
.L2row:
    vbroadcastsd (%r8,%rax,8), %ymm2
    xor     %r11d, %r11d
.L2vec:
    lea     4(%r11), %r9
    cmp     %rdi, %r9
    jg      .L2tail
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    add     $4, %r11
    jmp     .L2vec
.L2tail:
    cmp     %rdi, %r11
    jge     .L2end
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    inc     %r11
    jmp     .L2tail
.L2end:
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .L2row

    vzeroupper
.Ldone:
    ret
    .size mvt, .-mvt
