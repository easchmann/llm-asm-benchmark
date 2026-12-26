    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments we'll need later
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = m
    movq    %rdx, %r10         # r10 = C
    movq    %rcx, %r11         # r11 = A

    # Precompute some useful constants
    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta (broadcast)

    # For each row i
    xorq    %r12, %r12         # r12 = i = 0
.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # Compute offset for row i in C: i*n
    movq    %r12, %rax
    imulq   %r8, %rax          # rax = i*n
    leaq    (%r10,%rax,8), %r13 # r13 = &C[i][0]

    # Compute offset for row i in A: i*m
    movq    %r12, %rax
    imulq   %r9, %rax          # rax = i*m
    leaq    (%r11,%rax,8), %r14 # r14 = &A[i][0]

    # For each column j from 0 to i (inclusive)
    xorq    %r15, %r15         # r15 = j = 0
.Lcol_loop:
    cmpq    %r12, %r15
    jg      .Lnext_row

    # Compute C[i*n + j] = alpha * sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k] + beta * C[i*n+j]
    # We'll accumulate the dot product in ymm0 (and possibly ymm1), then combine.

    # Zero the accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Load row i of A: A[i*m : i*m+m]
    movq    %r14, %rax         # rax = &A[i][0]
    # Load row j of A: A[j*m : j*m+m]
    movq    %r15, %rbx
    imulq   %r9, %rbx          # rbx = j*m
    leaq    (%r11,%rbx,8), %rbx # rbx = &A[j][0]

    # Process m elements, using unrolling by 4 (each AVX2 register holds 4 doubles)
    movq    %r9, %rcx          # rcx = m
    xorq    %rdx, %rdx         # rdx = k = 0 (offset in elements)

.Ldot_loop:
    cmpq    %rcx, %rdx
    jge     .Ldot_done

    # Check if we have at least 4 elements left
    movq    %rcx, %rsi
    subq    %rdx, %rsi         # rsi = m - k
    cmpq    $4, %rsi
    jl      .Lscalar_loop

    # Load 4 doubles from A[i] and A[j]
    vmovupd (%rax,%rdx,8), %ymm1
    vmovupd (%rbx,%rdx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += ymm1 * ymm2
    addq    $4, %rdx
    jmp     .Ldot_loop

.Lscalar_loop:
    cmpq    %rcx, %rdx
    jge     .Ldot_done
    vmovsd  (%rax,%rdx,8), %xmm1
    vmovsd  (%rbx,%rdx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    $1, %rdx
    jmp     .Lscalar_loop

.Ldot_done:
    # Now compute: result = alpha * dot_product + beta * C[i][j]
    # ymm0 has the dot product (in lower lane, we need to sum the 4 components of ymm0)
    # Reduce ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum of low 2 doubles
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0 = dot product

    # Multiply by alpha
    vmulsd  %xmm0, %xmm14, %xmm0  # (alpha * dot)

    # Load C[i][j]
    movq    %r10, %rax
    movq    %r12, %rbx
    imulq   %r8, %rbx
    addq    %r15, %rbx
    leaq    (%rax,%rbx,8), %rax   # rax = &C[i][j]
    vmovsd  (%rax), %xmm1

    # beta * C[i][j]
    vmulsd  %xmm1, %xmm15, %xmm1

    # Add alpha*dot + beta*C
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result back to C[i][j]
    vmovsd  %xmm0, (%rax)

    # Increment j
    incq    %r15
    jmp     .Lcol_loop

.Lnext_row:
    # Increment i
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk
