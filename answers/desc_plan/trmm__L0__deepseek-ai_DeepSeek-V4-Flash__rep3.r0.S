    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store m in r14, n in r15
    movq    %rdi, %r14
    movq    %rsi, %r15

    # Keep alpha in xmm0 (we won't clobber it)

    # Outer loop over i = 0 .. m-1
    xorl    %ebx, %ebx          # i = 0
.Li_loop:
    cmpq    %r14, %rbx
    jge     .Ldone

    # Compute pointer to B row i: B + i*n*8
    movq    %rbx, %rax
    imulq   %r15, %rax          # i * n
    shlq    $3, %rax            # * 8
    leaq    (%rcx,%rax), %r13   # r13 = &B[i][0]

    # Inner loop over k = i+1 .. m-1
    leaq    1(%rbx), %r12       # k = i+1
    cmpq    %r14, %r12
    jge     .Lalpha_loop        # if no k loop, skip

.Lk_loop:
    # Compute a_val = A[k*m + i], store it in xmm1
    movq    %r12, %rax
    imulq   %r14, %rax          # k * m
    addq    %rbx, %rax          # + i
    shlq    $3, %rax            # * 8
    movsd   (%rdx,%rax), %xmm1  # a_val

    # Compute pointer to B row k: B + k*n*8
    movq    %r12, %rax
    imulq   %r15, %rax          # k * n
    shlq    $3, %rax            # * 8
    leaq    (%rcx,%rax), %r8    # r8 = &B[k][0]

    # Loop over j in chunks of 4 by adjusting pointers
    xorl    %r9d, %r9d          # j = 0 (in doubles)
    movq    %r13, %r10          # r10 = current B i row pointer (acts as accumulator)

.Lj_chunk:
    # Check if at least 4 elements remain
    leaq    4(%r9), %r11
    cmpq    %r15, %r11
    jg      .Ltail

    # Load 4 doubles from B[k][j]
    vmovupd (%r8,%r9,8), %ymm2

    # Broadcast a_val into ymm3
    vbroadcastsd %xmm1, %ymm3

    # Load 4 doubles from B[i][j] (accumulator)
    vmovupd (%r10,%r9,8), %ymm4

    # Multiply and add
    vfmadd231pd %ymm3, %ymm2, %ymm4

    # Store back
    vmovupd %ymm4, (%r10,%r9,8)

    addq    $4, %r9
    jmp     .Lj_chunk

.Ltail:
    # Scalar remainder
.Lscalar_loop:
    cmpq    %r15, %r9
    jge     .Lnext_k

    movsd   (%r8,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r10,%r9,8), %xmm2
    movsd   %xmm2, (%r10,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

.Lnext_k:
    incq    %r12
    cmpq    %r14, %r12
    jl      .Lk_loop

.Lalpha_loop:
    # Multiply all elements of row i by alpha
    xorl    %r9d, %r9d
    # Alpha broadcast in ymm0 (use xmm0 as is, broadcast when needed)
    vbroadcastsd %xmm0, %ymm5

.Lalpha_chunk:
    leaq    4(%r9), %r11
    cmpq    %r15, %r11
    jg      .Lalpha_tail

    vmovupd (%r13,%r9,8), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%r9,8)

    addq    $4, %r9
    jmp     .Lalpha_chunk

.Lalpha_tail:
.Lalpha_scalar:
    cmpq    %r15, %r9
    jge     .Lnext_i

    movsd   (%r13,%r9,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%r13,%r9,8)

    incq    %r9
    jmp     .Lalpha_scalar

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
