    .text
    .globl mvt
    .type mvt, @function
mvt:
    xor     %eax, %eax              # i = 0
    mov     %r9, %r10               # row pointer
.Lloop_i:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%r8,%rax,8), %xmm1     # y_2[i]
    vmovsd  (%rsi,%rax,8), %xmm0    # running x1[i]
    xor     %r11d, %r11d            # j = 0
.Lloop_j:
    vmovsd  (%r10,%r11,8), %xmm2    # a = A[i*n+j]
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0     # x1[i] += a*y_1[j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)    # x2[j] += a*y_2[i]
    inc     %r11
    cmp     %rdi, %r11
    jl      .Lloop_j
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r10,%rdi,8), %r10     # next row
    inc     %rax
    jmp     .Lloop_i
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
