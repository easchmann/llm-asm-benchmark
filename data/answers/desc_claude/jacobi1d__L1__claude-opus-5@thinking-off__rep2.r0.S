    .text
    .globl jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    # count = n - 2  (number of interior elements, >= 1)
    movq    %rsi, %r8
    subq    $2, %r8

    # broadcast 1/3
    vmovsd  .Lthird(%rip), %xmm4
    vbroadcastsd .Lthird(%rip), %ymm5

    # vector trip count: nvec = count & ~3 ; i.e. number of elems done by SIMD
    movq    %r8, %r9
    andq    $-4, %r9                # r9 = vectorized element count

.Ltstep:
    # ---------------- B[1..n-2] = (A[i-1]+A[i]+A[i+1])/3 ----------------
    xorq    %rax, %rax              # j = 0 (element offset from index 1)
    testq   %r9, %r9
    je      .Lb_tail

.Lb_vec:
    leaq    (%rdx,%rax,8), %r10     # &A[j]  == &A[(j+1)-1]
    vmovupd (%r10), %ymm0           # A[i-1]
    vmovupd 8(%r10), %ymm1          # A[i]
    vmovupd 16(%r10), %ymm2         # A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%rax,8)   # &B[j+1]
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lb_vec

.Lb_tail:
    cmpq    %r8, %rax
    jae     .Lb_end
.Lb_sc:
    leaq    (%rdx,%rax,8), %r10
    vmovsd  (%r10), %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vaddsd  16(%r10), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lb_sc
.Lb_end:

    # ---------------- A[1..n-2] = (B[i-1]+B[i]+B[i+1])/3 ----------------
    xorq    %rax, %rax
    testq   %r9, %r9
    je      .La_tail

.La_vec:
    leaq    (%rcx,%rax,8), %r10     # &B[j]
    vmovupd (%r10), %ymm0
    vmovupd 8(%r10), %ymm1
    vmovupd 16(%r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%rax,8)   # &A[j+1]
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .La_vec

.La_tail:
    cmpq    %r8, %rax
    jae     .La_end
.La_sc:
    leaq    (%rcx,%rax,8), %r10
    vmovsd  (%r10), %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vaddsd  16(%r10), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .La_sc
.La_end:

    subq    $1, %rdi
    jne     .Ltstep

    vzeroupper
.Ldone:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .quad   0x3fd5555555555555      # 0.3333333333333333 (= 1.0/3.0, nearest double)
    .section .note.GNU-stack,"",@progbits
