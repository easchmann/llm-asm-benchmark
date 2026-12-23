    .text
    .globl  axpy
    .type   axpy, @function
# void axpy(long n /*rdi*/, double a /*xmm0*/,
#           const double *x /*rsi*/, double *y /*rdx*/)
axpy:
    vbroadcastsd %xmm0, %ymm0        # ymm0 = [a, a, a, a]; xmm0 still holds a
    movq    %rdi, %rax               # rax = n
    andq    $-4, %rax                # rax = n & -4: end of the vector part
    xorl    %ecx, %ecx               # i = 0

.Lvec_loop:                          # vector part: 4 doubles per iteration
    cmpq    %rax, %rcx
    jae     .Lvec_done
    vmovupd (%rsi,%rcx,8), %ymm1     # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1   # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)     # y[i..i+3] = ymm1
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:                          # scalar part: remaining n mod 4 elements
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1     # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)     # y[i] = xmm1
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
