.text
.globl trmm
.type trmm, @function
.align 16
trmm:
    # void trmm(long m, long n, double alpha,
    #           const double *A, double *B)
    # System V AMD64: RDI=m, RSI=n, RDX=alpha,
    # RCX=A, R8=B

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # m
    movq    %rsi, %r15        # n
    movsd   %xmm0, %xmm15     # alpha
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # B

    # --------------------------------------------------------
    #  Scale B by alpha  (B := alpha * B)
    # --------------------------------------------------------
    testq   %r15, %r15
    jle     .Lafter_scale
    testq   %r14, %r14
    jle     .Lafter_scale

    movsd   %xmm15, %xmm0
    vbroadcastsd %xmm0, %ymm0     # broadcast alpha to YMM

    movq    %r15, %rcx
    shlq    $3, %rcx                # n * 8  (bytes per row)
    movq    %r14, %rax
    imulq   %rcx, %rax              # m * n * 8  = total bytes
    movq    %r13, %rdi
    movq    %rax, %rdx              # total bytes counter

.Lscale_loop:
    cmpq    $32, %rdx
    jb      .Lscale_tail

    vmovupd (%rdi), %ymm1
    vmovupd 16(%rdi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm1, (%rdi)
    vmovupd %ymm2, 16(%rdi)
    addq    $32, %rdi
    subq    $32, %rdx
    jmp     .Lscale_loop

.Lscale_tail:
    cmpq    $16, %rdx
    jb      .Lscale_scalar
    vmovupd (%rdi), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rdi)
    addq    $16, %rdi
    subq    $16, %rdx

.Lscale_scalar:
    testq   %rdx, %rdx
    jz      .Lafter_scale
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rdi
    subq    $8, %rdx
    jnz     .Lscale_scalar

.Lafter_scale:
    # --------------------------------------------------------
    #  B := A^T * B   (A is unit lower triangular)
    #  Row i  gets  added  row k * A[k,i]   for k = i+1 .. m-1
    # --------------------------------------------------------
    testq   %r14, %r14
    jle     .Ldone

    movq    %r14, %rbp        # m
    decq    %rbp              # m-1  (last row index)
    jmp     .Lrow_test

.Lrow_loop:
    # process row i
    movq    %rbp, %rdi        # i
    movq    %r14, %rax
    subq    %rdi, %rax        # m - i
    decq    %rax              # rows_below = m - i - 1
    testq   %rax, %rax
    jz      .Lnext_row        # nothing below diagonal

    # pointer to B[i,*]
    movq    %r13, %rsi
    imulq   %r15, %rdi        # i * n
    shlq    $3, %rdi          # *8
    addq    %rsi, %rdi        # B + i*n*8

    # pointer to A[i+1,i]
    movq    %r12, %r8
    leaq    1(%rbp), %rax
    imulq   %r14, %rax        # (i+1) * m
    addq    %rbp, %rax        # + i
    shlq    $3, %rax
    addq    %r8, %rax         # A + ((i+1)*m + i)*8
    movq    %rax, %r8

    # stride between rows of A (m * 8)
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r9

    # stride between rows of B (n * 8)
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r10

    movq    %rax, %r11        # n*8  (row stride B)

    # --------------------------------------------------------
    #  inner loop over k = i+1 .. m-1
    # --------------------------------------------------------
.Lk_loop:
    vmovsd  (%r8), %xmm1          # load A[k,i]
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm1, %xmm2
    je      .Lk_skip              # skip if zero

    # vectorised daxpy: B[i,*] += A[k,i] * B[k,*]
    movq    %r13, %rax            # B base
    leaq    (%rax,%r10), %rax     # B + k*n*8
    movq    %r11, %rcx            # remaining bytes in row

    vbroadcastsd %xmm1, %ymm0     # broadcast A[k,i] to YMM
    vmovq   %xmm1, %xmm0          # broadcast A[k,i] to XMM (low 64 bits)

.Lvec_loop:
    cmpq    $32, %rcx
    jb      .Lvec_tail

    vmovupd (%rax), %ymm1
    vmovupd 16(%rax), %ymm2
    vfmadd231pd %ymm0, %ymm1, (%rdi)
    vfmadd231pd %ymm0, %ymm2, 16(%rdi)
    addq    $32, %rax
    addq    $32, %rdi
    subq    $32, %rcx
    jmp     .Lvec_loop

.Lvec_tail:
    cmpq    $16, %rcx
    jb      .Lscalar_loop
    vmovupd (%rax), %xmm1
    vfmadd231pd %xmm0, %xmm1, (%rdi)
    addq    $16, %rax
    addq    $16, %rdi
    subq    $16, %rcx

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Lk_skip
    vmovsd  (%rax), %xmm1
    vfmadd231sd %xmm0, %xmm1, (%rdi)
    addq    $8, %rax
    addq    $8, %rdi
    subq    $8, %rcx
    jnz     .Lscalar_loop

.Lk_skip:
    addq    %r9, %r8              # next row of A
    addq    %r10, %r10            # next row of B (k++)
    subq    $1, %rax              # rows_below--
    jnz     .Lk_loop

.Lnext_row:
    decq    %rbp
.Lrow_test:
    testq   %rbp, %rbp
    jns     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
