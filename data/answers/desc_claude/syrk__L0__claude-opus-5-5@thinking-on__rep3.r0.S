    .text
    .globl  syrk
    .type   syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx

    leaq    0(,%rsi,8), %rbx        # rbx = m*8 (row stride of A in bytes)
    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r9               # r9  = &A[i*m]
    movq    %rdx, %r10              # r10 = &C[i*n]

.Li_loop:
    xorq    %r11, %r11              # j = 0
    movq    %rcx, %rax              # rax = &A[j*m]

.Lj_loop:
    vmulsd  (%r10,%r11,8), %xmm1, %xmm2     # acc = beta * C[i*n+j]
    xorq    %rdx, %rdx                      # k = 0

.Lk_loop:
    vmulsd  (%r9,%rdx,8), %xmm0, %xmm3      # t = alpha * A[i*m+k]
    vmulsd  (%rax,%rdx,8), %xmm3, %xmm3     # t = t * A[j*m+k]
    vaddsd  %xmm3, %xmm2, %xmm2             # acc += t
    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lk_loop

    vmovsd  %xmm2, (%r10,%r11,8)            # C[i*n+j] = acc
    addq    %rbx, %rax                      # next row of A for j
    incq    %r11
    cmpq    %r8, %r11
    jle     .Lj_loop                        # while j <= i

    addq    %rbx, %r9                       # next row of A for i
    leaq    (%r10,%rdi,8), %r10             # next row of C
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
