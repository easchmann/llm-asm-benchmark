.text
.globl axpy
.type axpy,@function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    vbroadcastsd %xmm0, %ymm0   # broadcast a into all 4 lanes of ymm0

    xor     %rax, %rax         # rax = current index
    mov     %rdi, %rcx
    and     $-4, %rcx          # rcx = n rounded down to multiple of 4

    cmp     %rcx, %rax         # computes rax - rcx
    jge     .Lrem_setup        # if rax >= rcx, skip vector loop

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Lvec_loop         # continue while rax < rcx

.Lrem_setup:
    cmp     %rdi, %rax
    jge     .Ldone

.Lrem_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lrem_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
