# trmv: y = L * x, where L is an n x n lower-triangular matrix (row-major)
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y

.text
.globl trmv
.type trmv, @function
trmv:
    pushq   %rbx

    xorq    %rax, %rax            # i = 0

.Louter:
    cmpq    %rdi, %rax
    jge     .Lout_done

    # row pointer: r9 = &L[i*n]
    movq    %rax, %r8
    imulq   %rdi, %r8             # r8 = i*n
    leaq    (%rsi,%r8,8), %r9     # r9 = L + i*n*8

    leaq    1(%rax), %rbx         # limit = i + 1  (number of valid j's)
    movq    %rbx, %r11
    andq    $-4, %r11             # vector_limit = limit rounded down to multiple of 4

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10            # j = 0

.Lvec:
    cmpq    %r11, %r10
    jge     .Lvec_done
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = horizontal sum of the 4 lanes

.Lscalar:
    cmpq    %rbx, %r10
    jge     .Lscalar_done
    vmovsd  (%r9,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar

.Lscalar_done:
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    jmp     .Louter

.Lout_done:
    popq    %rbx
    vzeroupper
    ret

.size trmv, .-trmv
