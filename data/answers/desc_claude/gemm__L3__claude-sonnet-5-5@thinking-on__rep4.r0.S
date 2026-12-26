    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %r12
    lea  (,%rsi,8), %rbx          # row stride of B and C in bytes
.Lrow:
    xor  %eax, %eax
.Lscale:
    vmovsd (%rcx,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%rax,8)
    inc  %rax
    cmp  %rsi, %rax
    jne  .Lscale

    xor  %r10d, %r10d
    mov  %r9, %r11
.Lk:
    vmovsd (%r8,%r10,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
    xor  %eax, %eax
.Lv:
    lea  4(%rax), %r12
    cmp  %rsi, %r12
    ja   .Ltail
    vmulpd (%r11,%rax,8), %ymm3, %ymm4
    vaddpd (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    mov  %r12, %rax
    jmp  .Lv
.Ltail:
    cmp  %rsi, %rax
    jae  .Lkdone
    vmulsd (%r11,%rax,8), %xmm3, %xmm4
    vaddsd (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    inc  %rax
    jmp  .Ltail
.Lkdone:
    add  %rbx, %r11
    inc  %r10
    cmp  %rdx, %r10
    jne  .Lk

    add  %rbx, %rcx
    lea  (%r8,%rdx,8), %r8
    dec  %rdi
    jnz  .Lrow

    vzeroupper
    pop  %r12
    pop  %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
