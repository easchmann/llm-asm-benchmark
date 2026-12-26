# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
.globl trmv
.text
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            # i = 0

.Lrow_loop:
    # compute row pointer: L + i*n
    movq    %r8, %r9
    imulq   %rdi, %r9
    leaq    (%rsi,%r9,8), %r10  # r10 = &L[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rax, %rax          # j = 0

    movq    %r8, %r11
    addq    $1, %r11            # count = i+1
    movq    %r11, %r9
    andq    $-4, %r9            # r9 = count rounded down to multiple of 4

.Lj_vec_loop:
    cmpq    %r9, %rax
    jge     .Lj_vec_done
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .Lj_vec_loop

.Lj_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Lj_scalar_loop:
    cmpq    %r11, %rax
    jge     .Lj_scalar_done
    vmovsd  (%r10,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Lj_scalar_loop

.Lj_scalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    $1, %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret
