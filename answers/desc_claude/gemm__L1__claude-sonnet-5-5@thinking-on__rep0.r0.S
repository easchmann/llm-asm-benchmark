    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbx
    lea     (,%rsi,8), %rbx          # row stride in bytes for B and C
    vbroadcastsd %xmm1, %ymm1        # beta (low lane of xmm1 stays valid)
.Li:
    # scale row of C by beta
    xor     %r11, %r11
    mov     %rsi, %rax
    and     $-4, %rax
.Ls4:
    cmp     %rax, %r11
    jae     .Ls1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    add     $4, %r11
    jmp     .Ls4
.Ls1:
    cmp     %rsi, %r11
    jae     .Lsd
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%r11,8)
    inc     %r11
    jmp     .Ls1
.Lsd:
    xor     %r10, %r10               # k
.Lk:
    cmp     %rdx, %r10
    jae     .Lkd
    vmulsd  (%r8), %xmm0, %xmm3      # alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3
    add     $8, %r8
    xor     %r11, %r11
.Lj4:
    lea     4(%r11), %rax
    cmp     %rsi, %rax
    ja      .Lj1
    vmulpd  (%r9,%r11,8), %ymm3, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    mov     %rax, %r11
    jmp     .Lj4
.Lj1:
    cmp     %rsi, %r11
    jae     .Lnext
    vmulsd  (%r9,%r11,8), %xmm3, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    inc     %r11
    jmp     .Lj1
.Lnext:
    add     %rbx, %r9
    inc     %r10
    jmp     .Lk
.Lkd:
    mov     %rdx, %rax
    imul    %rbx, %rax
    sub     %rax, %r9                # reset B pointer
    add     %rbx, %rcx               # next row of C
    dec     %rdi
    jnz     .Li
    vzeroupper
    pop     %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
