    .text
    .globl mvt
    .type mvt, @function
# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
mvt:
    test    %rdi, %rdi
    jle     .Ldone

    # Part 1: x1[i] += dot(A[i,:], y_1)
    xor     %eax, %eax              # i
    mov     %r9, %r10               # row pointer
.Lp1_outer:
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r11d, %r11d
.Lp1_inner:
    cmp     %rdi, %r11
    jge     .Lp1_end
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    jmp     .Lp1_inner
.Lp1_end:
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp1_outer

    # Part 2: x2[j] += A[i,j] * y_2[i]
    xor     %eax, %eax
    mov     %r9, %r10
.Lp2_outer:
    vbroadcastsd (%r8,%rax,8), %ymm2
    xor     %r11d, %r11d
.Lp2_vec:
    lea     4(%r11), %rsi
    cmp     %rdi, %rsi
    jg      .Lp2_tail
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    add     $4, %r11
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %rdi, %r11
    jge     .Lp2_next
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    inc     %r11
    jmp     .Lp2_tail
.Lp2_next:
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp2_outer

    vzeroupper
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
