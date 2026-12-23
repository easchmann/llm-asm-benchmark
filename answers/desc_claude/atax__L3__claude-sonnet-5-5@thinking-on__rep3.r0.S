    .text
    .globl atax
    .type atax, @function
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    mov     %rdi, %r10              # r10 = m (saved)
# ---- Phase 1: tmp[i] = dot(A[i,:], x) ----
.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.L1v:
    lea     4(%rax), %r11
    cmp     %rsi, %r11
    jg      .L1h
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %r11, %rax
    jmp     .L1v
.L1h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.L1t:
    cmp     %rsi, %rax
    jge     .L1d
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .L1t
.L1d:
    vmovsd  %xmm0, (%r9)
    add     $8, %r9
    mov     %rsi, %r11
    shl     $3, %r11
    add     %r11, %rdx
    dec     %rdi
    jnz     .Lrow1
# ---- zero y ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %eax, %eax
.Lz:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lz
# ---- Phase 2: y += A[i,:] * tmp[i], rows processed backwards ----
.Lrow2:
    mov     %rsi, %r11
    shl     $3, %r11
    sub     %r11, %rdx
    sub     $8, %r9
    vbroadcastsd (%r9), %ymm2
    xor     %eax, %eax
.L2v:
    lea     4(%rax), %r11
    cmp     %rsi, %r11
    jg      .L2t
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    mov     %r11, %rax
    jmp     .L2v
.L2t:
    cmp     %rsi, %rax
    jge     .L2d
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    jmp     .L2t
.L2d:
    dec     %r10
    jnz     .Lrow2
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
