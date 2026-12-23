.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 argument registers:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
#   rdx = C, rcx = A

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12              # r12 = C
    movq    %rcx, %r13              # r13 = A
    movq    %rdi, %r14              # r14 = n
    movq    %rsi, %r15              # r15 = m
    vmovapd %xmm0, %xmm14           # xmm14 = alpha
    vmovapd %xmm1, %xmm15           # xmm15 = beta

    leaq    0(, %r15, 8), %r10       # r10 = A row stride in bytes
    leaq    0(, %r14, 8), %r11       # r11 = C row stride in bytes

    xorl    %ebx, %ebx              # i = 0
    movq    %r13, %r8               # r8  = &A[i,0]
    movq    %r12, %r9               # r9  = &C[i,0]

.Lrow_loop:
    xorl    %ebp, %ebp              # j = 0
    movq    %r13, %rdx              # rdx = &A[j,0]

    # While at least four columns remain, compute four dot products
    # together.  This reuses each loaded vector of A[i,:] four times.
    cmpq    $3, %rbx
    jb      .Lremaining_check

.Lquad_j_loop:
    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx                # byte offset after floor(m/4)*4 elements
    xorl    %eax, %eax              # current byte offset in k

    vxorpd  %ymm0, %ymm0, %ymm0     # dot(A[i], A[j])
    vxorpd  %ymm1, %ymm1, %ymm1     # dot(A[i], A[j+1])
    vxorpd  %ymm2, %ymm2, %ymm2     # dot(A[i], A[j+2])
    vxorpd  %ymm3, %ymm3, %ymm3     # dot(A[i], A[j+3])

    testq   %rcx, %rcx
    jz      .Lquad_reduce

.Lquad_k_loop:
    vmovupd (%r8, %rax), %ymm4       # four entries of A[i,:]
    leaq    (%rdx, %rax), %rdi

    vmovupd (%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r10, %rdi

    vmovupd (%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    %r10, %rdi

    vmovupd (%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    %r10, %rdi

    vmovupd (%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $32, %rax
    cmpq    %rax, %rcx
    jne     .Lquad_k_loop

.Lquad_reduce:
    # Horizontally reduce the four vector accumulators.
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Handle the final zero to three k elements.
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      .Lquad_store

.Lquad_tail:
    vmovsd  (%r8, %rax), %xmm4
    leaq    (%rdx, %rax), %rdi

    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r10, %rdi

    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    %r10, %rdi

    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    addq    %r10, %rdi

    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %rax
    decq    %rcx
    jnz     .Lquad_tail

.Lquad_store:
    leaq    (%r9, %rbp, 8), %rsi

    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  0(%rsi), %xmm15, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsi)

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  8(%rsi), %xmm15, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rsi)

    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  16(%rsi), %xmm15, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rsi)

    vmulsd  %xmm14, %xmm3, %xmm3
    vmulsd  24(%rsi), %xmm15, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%rsi)

    addq    $4, %rbp
    leaq    (%rdx, %r10, 4), %rdx    # advance four A rows
    leaq    3(%rbp), %rax
    cmpq    %rbx, %rax               # another group if j+3 <= i
    jbe     .Lquad_j_loop

.Lremaining_check:
    cmpq    %rbx, %rbp
    ja      .Lrow_done               # all columns 0..i are finished

    # Compute one remaining dot product at a time.  The main loop is
    # unrolled by sixteen elements, followed by vectors of four and a
    # scalar tail.
.Lsingle_j_loop:
    movq    %r8, %rsi               # rsi = walking pointer into A[i,:]
    movq    %rdx, %rdi              # rdi = walking pointer into A[j,:]
    movq    %r15, %rcx              # rcx = number of k elements left

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Ldot16_check:
    cmpq    $16, %rcx
    jb      .Ldot4_check

    vmovupd 0(%rsi), %ymm4
    vmulpd  0(%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  32(%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  64(%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  96(%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdi
    subq    $16, %rcx
    jmp     .Ldot16_check

.Ldot4_check:
    cmpq    $4, %rcx
    jb      .Ldot_reduce

    vmovupd (%rsi), %ymm4
    vmulpd  (%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Ldot4_check

.Ldot_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Lsingle_store

.Ldot_scalar_tail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Ldot_scalar_tail

.Lsingle_store:
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  (%r9, %rbp, 8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rbp, 8)

    incq    %rbp
    addq    %r10, %rdx              # next A[j,0]
    cmpq    %rbx, %rbp
    jbe     .Lsingle_j_loop          # continue while j <= i

.Lrow_done:
    addq    %r10, %r8               # next A[i,0]
    addq    %r11, %r9               # next C[i,0]
    incq    %rbx
    cmpq    %rbx, %r14
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
