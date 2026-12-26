# void axpy(long n, double a, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast 'a' into ymm1; xmm0 keeps the scalar value untouched for the tail loop.
    vbroadcastsd %xmm0, %ymm1

    xor %rax, %rax            # rax = current index i
    mov %rdi, %rcx
    and $-4, %rcx              # rcx = largest multiple of 4 <= n

.Lvec_loop:
    cmp %rcx, %rax
    jge .Ltail

    vmovupd (%rsi,%rax,8), %ymm2   # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3   # load y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2    # a * x
    vaddpd  %ymm2, %ymm3, %ymm3    # + y
    vmovupd %ymm3, (%rdx,%rax,8)   # store result

    add $4, %rax
    jmp .Lvec_loop

.Ltail:
    cmp %rdi, %rax
    jge .Ldone

    vmovsd (%rsi,%rax,8), %xmm2    # x[i]
    vmulsd %xmm0, %xmm2, %xmm2     # a * x[i]
    vmovsd (%rdx,%rax,8), %xmm3    # y[i]
    vaddsd %xmm2, %xmm3, %xmm3     # + y[i]
    vmovsd %xmm3, (%rdx,%rax,8)    # store

    inc %rax
    jmp .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
