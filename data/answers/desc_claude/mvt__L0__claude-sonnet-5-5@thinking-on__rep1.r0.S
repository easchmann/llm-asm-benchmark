    .text
    .globl mvt
    .type mvt, @function
mvt:
    test    %rdi, %rdi
    jle     .Ldone
    push    %rbx
    push    %r12
    mov     %r9, %r12            # A base
    mov     %r9, %r11            # row pointer
    lea     (,%rdi,8), %r9       # row stride in bytes
    mov     %rdi, %rbx           # row counter

# ---- part 1: x1[i] += dot(A[i,:], y1) ----
.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Lv1:
    lea     4(%rax), %r10
    cmp     %rdi, %r10
    jg      .Lt1
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %r10, %rax
    jmp     .Lv1
.Lt1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lt1l:
    cmp     %rdi, %rax
    jge     .Lt1d
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lt1l
.Lt1d:
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     %r9, %r11
    dec     %rbx
    jnz     .Lrow1

# ---- part 2: x2[i] += A[j,i]*y2[j] ----
    mov     %r12, %r11
    mov     %rdi, %rbx
.Lrow2:
    vbroadcastsd (%r8), %ymm2
    xor     %eax, %eax
.Lv2:
    lea     4(%rax), %r10
    cmp     %rdi, %r10
    jg      .Lt2
    vmulpd  (%r11,%rax,8), %ymm2, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    mov     %r10, %rax
    jmp     .Lv2
.Lt2:
    cmp     %rdi, %rax
    jge     .Lt2d
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lt2
.Lt2d:
    add     %r9, %r11
    add     $8, %r8
    dec     %rbx
    jnz     .Lrow2

    vzeroupper
    pop     %r12
    pop     %rbx
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
