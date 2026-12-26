.text
.globl axpy
.type axpy,@function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    vbroadcastsd %xmm0, %ymm0   # broadcast a into all 4 lanes of ymm0 (low 64 bits of xmm0 still = a)

    xor     %rax, %rax         # rax = current index
    mov     %rdi, %rcx
    and     $-4, %rcx          # rcx = n rounded down to multiple of 4

    cmp     %rax, %rcx
    jle     .Lrem_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %rax, %rcx
    jl      .Lvec_loop

.Lrem_setup:
    cmp     %rax, %rdi
    jle     .Ldone

.Lrem_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    inc     %rax
    cmp     %rax, %rdi
    jl      .Lrem_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
