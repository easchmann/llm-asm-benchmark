.text
.globl scal
# void scal(long n, double a, double *x)
# n in %rdi, a in %xmm0, x in %rsi
scal:
    test %rdi, %rdi          # if n <= 0, return (n >= 1 per spec)
    jle .Lreturn

    cmp $4, %rdi
    jl .Lscalar_init         # for n < 4, handle all elements scalar

    # n >= 4: broadcast scalar a to all lanes in ymm1
    vbroadcastsd %xmm0, %ymm1

    mov %rsi, %rdx           # rdx = x
    mov %rdi, %rcx           # rcx = remaining count
    xor %eax, %eax           # rax = processed count (index)

.Lvecloop:
    cmp $4, %rcx
    jl .Lvec_done

    vmovupd (%rdx,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0   # ymm0 = ymm1 * ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    add $4, %rax
    sub $4, %rcx
    jmp .Lvecloop

.Lvec_done:
    # rcx = remainder, rax = index of first remainder
    test %rcx, %rcx
    jz .Lreturn              # no remainder, done
    # fall through to scalar loop for the remaining elements

.Lscalar_loop:
    movsd (%rdx,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lscalar_loop
    jmp .Lreturn

.Lscalar_init:
    # n < 4: process all elements scalar
    mov %rsi, %rdx
    mov %rdi, %rcx
    xor %eax, %eax
    jmp .Lscalar_loop

.Lreturn:
    vzeroupper
    ret
