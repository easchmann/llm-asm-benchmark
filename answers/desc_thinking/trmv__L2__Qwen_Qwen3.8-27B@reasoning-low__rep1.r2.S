.text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# System V: rdi=n, rsi=L, rdx=x, rcx=y

trmv:
    pushq   %r12
    pushq   %r13
    movq    %rdi, %r8       # r8  = n
    movq    %rsi, %r9       # r9  = L
    movq    %rdx, %r10      # r10 = x (original base)
    movq    %rcx, %r11      # r11 = y

    xorq    %rax, %rax      # i = 0
    cmpq    $0, %r8
    jle     .Ldone

.Lrow_loop:
    # rcx = L + i*n*8  (start of row i)
    movq    %r8, %rcx
    imulq   %rax, %rcx
    leaq    (%r9, %rcx, 8), %rcx

    # count = i + 1  (elements in lower triangle of row i)
    leaq    1(%rax), %rdx

    # Reset x pointer to start for this row
    movq    %r10, %r12

    # --- Vectorized part: 4 doubles per iteration ---
    movq    %rdx, %r13
    shrq    $2, %r13        # r13 = count / 4

    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %r13, %r13
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%rcx), %ymm1
    vmulpd  (%r12), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    addq    $32, %r12
    decq    %r13
    jnz     .Lvec_loop
.Lvec_done:

    # Horizontal reduce ymm0 -> scalar in xmm2
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm2
    vaddpd    %xmm1, %xmm2, %xmm2
    movhlps   %xmm2, %xmm1
    addsd     %xmm1, %xmm2

    # --- Scalar remainder: 0 to 3 elements ---
    movq    %rdx, %r13
    andq    $3, %r13
    testq   %r13, %r13
    jz      .Lstore

.Lrem_loop:
    movsd   (%rcx), %xmm1
    mulsd   (%r12), %xmm1
    addsd   %xmm1, %xmm2
    addq    $8, %rcx
    addq    $8, %r12
    decq    %r13
    jnz     .Lrem_loop

.Lstore:
    # y[i] = result
    movsd   %xmm2, (%r11, %rax, 8)

    incq    %rax
    cmpq    %r8, %rax
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
