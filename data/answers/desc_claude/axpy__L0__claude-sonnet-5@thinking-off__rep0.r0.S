.globl axpy
.text
.p2align 4
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */
    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0

    xor     %rax, %rax
    mov     %rdi, %rcx
    and     $~3, %rcx          /* rcx = n rounded down to multiple of 4 */

    test    %rcx, %rcx
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd213pd (%rdx,%rax,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Lvec_loop

.Ltail:
    cmp     %rdi, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd (%rdx,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
