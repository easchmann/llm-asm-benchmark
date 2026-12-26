    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12
    shlq    $3, %r12            # r12 = n*8  (row stride in bytes)

    xorq    %r8, %r8            # i = 0
    movq    %rsi, %r13          # r13 = pointer to row i of L (starts at L)

.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r11        # r11 = len = i+1

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
    xorq    %r10, %r10          # j = 0

    movq    %r11, %rax
    andq    $-4, %rax           # vec_len = len rounded down to multiple of 4

.Lvec:
    cmpq    %rax, %r10
    jge     .Lvec_done
    vmovupd (%r13,%r10,8), %ymm1   # L[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2  # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of the 4 partial sums

.Lscalar:
    cmpq    %r11, %r10
    jge     .Lstore
    vmovsd  (%r13,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    addq    %r12, %r13
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

    .size trmv, .-trmv
