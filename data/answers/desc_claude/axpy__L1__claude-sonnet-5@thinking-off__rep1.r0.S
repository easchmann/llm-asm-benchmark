.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0

    xor     %rax, %rax
    mov     %rdi, %rcx
    and     $-4, %rcx         # rcx = n rounded down to multiple of 4
    je      .Lscalar_loop

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd213pd (%rdx,%rax,8), %ymm0, %ymm1
    # ymm1 = ymm0*ymm1 + (y)  -- but we already loaded y into ymm2 unnecessarily
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Ldone_vzero

.Lscalar_body:
    vmovsd  (%rsi,%rax,8), %xmm1
    vfmadd213sd (%rdx,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_body

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret

.size axpy, .-axpy
