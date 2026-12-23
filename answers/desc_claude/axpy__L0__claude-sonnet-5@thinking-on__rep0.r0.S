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
    vbroadcastsd ymm1, xmm0

    xor rax, rax            # rax = current index i
    mov rcx, rdi
    and rcx, -4              # rcx = largest multiple of 4 <= n

.Lvec_loop:
    cmp rax, rcx
    jge .Ltail

    vmovupd ymm2, (rsi,rax,8)   # load x[i..i+3]
    vmovupd ymm3, (rdx,rax,8)   # load y[i..i+3]
    vmulpd  ymm2, ymm2, ymm1    # a * x
    vaddpd  ymm3, ymm3, ymm2    # + y
    vmovupd (rdx,rax,8), ymm3   # store result

    add rax, 4
    jmp .Lvec_loop

.Ltail:
    cmp rax, rdi
    jge .Ldone

    vmovsd xmm2, (rsi,rax,8)    # x[i]
    vmulsd xmm2, xmm2, xmm0     # a * x[i]
    vmovsd xmm3, (rdx,rax,8)    # y[i]
    vaddsd xmm3, xmm3, xmm2     # + y[i]
    vmovsd (rdx,rax,8), xmm3    # store

    inc rax
    jmp .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
