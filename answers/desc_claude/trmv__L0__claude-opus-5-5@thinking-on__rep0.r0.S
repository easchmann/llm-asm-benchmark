    .text
    .globl trmv
    .type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    lea     0(,%rdi,8), %r10        # row stride in bytes
    mov     %rsi, %r9               # r9 = &L[i*n]
    xor     %r8, %r8                # i = 0
.Lrow:
    lea     1(%r8), %r11            # m = i + 1
    and     $-4, %r11               # vector limit = m & ~3
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax              # j = 0
.Lvec:
    cmp     %r11, %rax
    jae     .Lreduce
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lvec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmp     %r8, %rax               # while j <= i
    ja      .Lstore
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    add     %r10, %r9
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
