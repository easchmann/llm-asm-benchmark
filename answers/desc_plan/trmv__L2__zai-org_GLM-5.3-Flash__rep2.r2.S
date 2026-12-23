# trmv - y <- L x, L lower triangular n x n, row-major, double precision.
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
# GNU assembler, AT&T syntax. Uses AVX and FMA3 (VEX.256, 4 doubles/vector).

    .text
    .globl trmv
    .type trmv, @function
trmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rcx, %rbx          # rbx = &y[i] (advances 8 bytes per row)
    mov     %rdx, %r12          # r12 = x (constant)
    mov     %rsi, %r13          # r13 = &L[i][0] (advances 8*n bytes per row)
    mov     %rdi, %r15
    shl     $3, %r15            # r15 = 8*n, row stride in bytes
    mov     $1, %r14            # r14 = len = i+1

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator
    vxorps  %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    xor     %eax, %eax              # rax = j

.Lvec_test:
    lea     4(%rax), %r9
    cmp     %r14, %r9
    ja      .Lscalar            # j+4 > len -> scalar tail

    vmovupd (%r13,%rax,8), %ymm0    # L[i][j .. j+3], all valid (j+3 <= i)
    vmovupd (%r12,%rax,8), %ymm1    # x[j .. j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # ymm2 += Lvec * xvec
    add     $4, %rax
    jmp     .Lvec_test

.Lscalar:
    cmp     %r14, %rax
    jae     .Lreduce
    movsd   (%r13,%rax,8), %xmm0    # L[i][j] (may be the diagonal element)
    movsd   (%r12,%rax,8), %xmm1    # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    inc     %rax
    jmp     .Lscalar

.Lreduce:
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [a2, a3]
    addpd   %xmm2, %xmm0            # xmm0 = [a0+a2, a1+a3]
    movhlps %xmm0, %xmm1            # xmm1[63:0] = a1+a3
    addsd   %xmm1, %xmm0            # xmm0 = a0+a1+a2+a3
    addsd   %xmm3, %xmm0            # add scalar tail sum
    movsd   %xmm0, (%rbx)           # y[i]

    add     %r15, %r13              # next row base
    add     $8, %rbx                # next y element
    inc     %r14                    # len++
    cmp     %rdi, %r14
    jle     .Lrow

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size trmv, .-trmv
