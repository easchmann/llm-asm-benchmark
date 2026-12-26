# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# SysV: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# for i in [0,n): for j in [0,i]:
#     C[i*n+j] = alpha * sum_k A[i*m+k]*A[j*m+k] + beta * C[i*n+j]

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    0(,%rsi,8), %r12        # r12 = row stride of A in bytes (m*8)
    movq    %rdx, %r13              # r13 = &C[i*n]
    movq    %rcx, %r10              # r10 = &A[i*m]
    movq    %rsi, %r14
    andq    $-4, %r14               # r14 = m rounded down to a multiple of 4
    xorq    %r8, %r8                # i = 0

.Li_loop:
    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # r11 = &A[j*m]

.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator 0
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator 1
    xorq    %rax, %rax              # k = 0

    # Unrolled by 8 with two accumulators
    movq    %rsi, %rdx
    andq    $-8, %rdx               # rdx = m rounded down to a multiple of 8
.Lk8_loop:
    cmpq    %rdx, %rax
    jge     .Lk8_done
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 32(%r10,%rax,8), %ymm5
    vmulpd  32(%r11,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $8, %rax
    jmp     .Lk8_loop
.Lk8_done:

    # Possibly one more block of 4
.Lk4_loop:
    cmpq    %r14, %rax
    jge     .Lk4_done
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk4_loop
.Lk4_done:

    # Horizontal reduction
    vaddpd  %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = full sum

    # Scalar tail
.Lk1_loop:
    cmpq    %rsi, %rax
    jge     .Lk_done
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk1_loop
.Lk_done:

    # C[i*n+j] = alpha*dot + beta*C[i*n+j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  (%r13,%r9,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r9,8)

    addq    %r12, %r11              # next row j of A
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj_loop                # while j <= i

    addq    %r12, %r10              # next row i of A
    leaq    (%r13,%rdi,8), %r13     # next row i of C
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
