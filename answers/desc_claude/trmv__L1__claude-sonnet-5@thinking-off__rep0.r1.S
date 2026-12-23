# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
#
# for each row i: y[i] = sum_{j=0}^{i} L[i][j] * x[j]

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12

    xorq    %r8, %r8            # r8 = i, current row index

.Lrow_loop:
    # row pointer: rsi + i*n*8
    movq    %r8, %r9
    imulq   %rdi, %r9           # r9 = i*n
    leaq    (%rsi,%r9,8), %r10  # r10 = &L[i][0]

    xorq    %rax, %rax          # rax = j
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    vxorpd  %xmm1, %xmm1, %xmm1 # scalar accumulator (for tail)

    movq    %r8, %r11
    addq    $1, %r11            # r11 = i+1 (number of elements in row)

    # vectorized loop: process 4 doubles at a time while j+4 <= i+1
    movq    %r11, %r12
    andq    $-4, %r12           # r12 = floor((i+1)/4)*4

.Lvec_loop:
    cmpq    %r12, %rax
    jge     .Lvec_done
    vmovupd (%r10,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm0 into xmm1-compatible scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1, %xmm1

.Lscalar_loop:
    cmpq    %r11, %rax
    jge     .Lrow_done
    vmovsd  (%r10,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %rax
    jmp     .Lscalar_loop

.Lrow_done:
    vmovsd  %xmm1, (%rcx,%r8,8)

    addq    $1, %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    popq    %r12
    vzeroupper
    ret

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
