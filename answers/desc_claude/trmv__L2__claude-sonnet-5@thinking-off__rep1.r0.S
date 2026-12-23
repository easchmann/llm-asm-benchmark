# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, L lower triangular (including diagonal), rest ignored.
#
# rdi = n
# rsi = L
# rdx = x
# rcx = y

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          # r8 = i, row index

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    xorq    %r9, %r9              # j = 0

    # row pointer: L + i*n
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10   # r10 = &L[i*n]

    # number of columns to process: i+1
    leaq    1(%r8), %r11          # r11 = i+1

    movq    %r11, %rax
    andq    $-4, %rax             # rax = largest multiple of 4 <= i+1

.Lcol_vec_loop:
    cmpq    %rax, %r9
    jge     .Lcol_vec_done

    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r9
    jmp     .Lcol_vec_loop

.Lcol_vec_done:
    # horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum

.Lcol_scalar_loop:
    cmpq    %r11, %r9
    jge     .Lrow_store

    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    jmp     .Lcol_scalar_loop

.Lrow_store:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv,.-trmv
