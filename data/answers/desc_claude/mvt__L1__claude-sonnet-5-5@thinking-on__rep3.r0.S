    .text
    .globl mvt
    .type mvt, @function
mvt:
    push    %rbx
    lea     -3(%rdi), %rbx          # n-3 limit for vector loops
    xor     %r10d, %r10d            # i = 0
    mov     %r9, %r11               # row pointer
1:  # part 1: x1[i] += dot(A[i], y_1)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
2:
    cmp     %rbx, %rax
    jge     3f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     2b
3:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
4:
    cmp     %rdi, %rax
    jge     5f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     4b
5:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    lea     (%r11,%rdi,8), %r11
    inc     %r10
    cmp     %rdi, %r10
    jl      1b

    # part 2: x2[k] += A[j][k] * y_2[j], row by row
    xor     %r10d, %r10d            # j = 0
    mov     %r9, %r11
6:
    vbroadcastsd (%r8,%r10,8), %ymm2
    xor     %eax, %eax
7:
    cmp     %rbx, %rax
    jge     8f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    jmp     7b
8:
    cmp     %rdi, %rax
    jge     9f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    jmp     8b
9:
    lea     (%r11,%rdi,8), %r11
    inc     %r10
    cmp     %rdi, %r10
    jl      6b

    vzeroupper
    pop     %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
