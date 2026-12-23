# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64: n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1, C -> rdx, A -> rcx
#
# For each i in [0,n):
#   For each j in [0,i]:
#     dot = sum_k A[i*m+k] * A[j*m+k]        (AVX dot product, 8 doubles/iteration,
#                                             two accumulators + scalar tail)
#     C[i*n+j] = beta*C[i*n+j] + alpha*dot
#
    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4
syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $24, %rsp                    # keep stack 16-byte aligned

    # spill arguments
    vmovsd %xmm0, (%rsp)               # alpha   at 0(%rsp)
    vmovsd %xmm1, 8(%rsp)              # beta    at 8(%rsp)
    movq   %rdi, %r13                  # r13 = n
    movq   %rsi, %r12                  # r12 = m
    movq   %rdx, %r14                  # r14 = C
    movq   %rcx, %r15                  # r15 = A

    xorl   %ebx, %ebx                  # i = 0

.Li_loop:                              # i-loop over rows of C / rows of A
    # rbp = rowC = C + i*n
    movq   %rbx, %rax
    imulq  %r13, %rax                   # i*n
    leaq   (%r14,%rax,8), %rbp
    # r10 = rowA_i = A + i*m
    movq   %rbx, %rax
    imulq  %r12, %rax                   # i*m
    leaq   (%r15,%rax,8), %r10

    xorl   %r11d, %r11d                 # j = 0

.Lj_loop:                              # j-loop over columns 0..i of row i
    # rdx = pb = A + j*m
    movq   %r11, %rax
    imulq  %r12, %rax                   # j*m
    leaq   (%r15,%rax,8), %rdx
    movq   %r10, %rax                   # rax = pa = rowA_i
    movq   %r12, %rcx                   # rcx = m (remaining count)

    vxorpd %ymm2, %ymm2, %ymm2          # accumulator 1 (also holds scalar tail)
    vxorpd %ymm3, %ymm3, %ymm3          # accumulator 2

.Ldot_vec8:                            # main loop: 8 doubles per iteration
    cmpq   $8, %rcx
    jb     .Ldot_vec4
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%rax), %ymm0
    vmovupd 32(%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $64, %rax
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Ldot_vec8

.Ldot_vec4:                            # leftover groups of 4 doubles
    cmpq   $4, %rcx
    jb     .Ldot_scalar
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Ldot_vec4

.Ldot_scalar:                          # leftover 1..3 doubles
    testq  %rcx, %rcx
    je     .Ldot_done
.Ldot_scalar_loop:
    vmovsd (%rax), %xmm0
    vmulsd (%rdx), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    addq   $8, %rax
    addq   $8, %rdx
    decq   %rcx
    jne    .Ldot_scalar_loop

.Ldot_done:                            # horizontal reduction of ymm2+ymm3
    vaddpd      %ymm3, %ymm2, %ymm2   # combine the two accumulators
    vextractf128 $1, %ymm2, %xmm0     # xmm0 = lanes 2,3
    vaddpd      %xmm0, %xmm2, %xmm0   # pairwise sums
    vhaddpd     %xmm0, %xmm0, %xmm0   # both lanes = total dot product

    # C[i*n+j] = beta*C[i*n+j] + alpha*dot
    vmulsd (%rsp), %xmm0, %xmm0           # alpha * dot
    vmovsd (%rbp,%r11,8), %xmm1
    vmulsd 8(%rsp), %xmm1, %xmm1          # beta * C[i*n+j]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%r11,8)

    incq   %r11
    cmpq   %rbx, %r11                     # j vs i
    jle    .Lj_loop                       # loop while j <= i

    incq   %rbx
    cmpq   %r13, %rbx                     # i vs n
    jl     .Li_loop                       # loop while i < n

    vzeroupper
    addq   $24, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
    .size syrk, .-syrk
