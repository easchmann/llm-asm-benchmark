    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments (System V AMD64 ABI):
    #   %rdi = m
    #   %rsi = n
    #   %xmm0 = alpha
    #   %rdx = A (const double *)
    #   %rcx = B (double *)

    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    movq    %rdi, %rbx      # m
    movq    %rsi, %r12      # n
    movsd   %xmm0, %xmm13   # alpha
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # B

    # We compute B = alpha * A^T * B
    # where A is m x m unit lower triangular.
    #
    # B is m x n, row-major.
    # We iterate i from 0 to m-1.
    # For each i:
    #   For k from i+1 to m-1:
    #     a_ki = A[k][i]
    #     B[i][j] += a_ki * B[k][j]  for all j
    #   B[i][j] *= alpha  for all j

    # Check if m is 0 (shouldn't happen per spec, but safe)
    cmpq    %rbx, $0
    jle     .Ldone

    # i loop: i from 0 to m-1
    movq    $0, %r15

.Louter_i:
    # r15 = i
    # Start with B[i] as base (A[i][i]=1, so k=i term is B[i] itself)
    # Now for k = i+1 to m-1:
    #   a_ki = A[k][i] = *(A + k*m + i)
    #   B[i][j] += a_ki * B[k][j] for all j

    leaq    1(%r15), %r11   # r11 = k, starts at i+1
    cmpq    %rbx, %r11
    jge     .Lscale_row      # if k >= m, skip to scaling

.Linner_k:
    # r11 = k
    # Compute a_ki = A[k][i]
    # A is m x m, row-major. A[k][i] is at A + k*m + i
    movq    %r11, %r10
    imulq   %rbx, %r10       # r10 = k * m
    addq    %r15, %r10       # r10 = k * m + i
    leaq    (%r13,%r10,8), %rax   # rax = &A[k][i]
    movsd   (%rax), %xmm2    # xmm2 = a_ki

    # Skip if zero
    comisd  $0.0, %xmm2
    je      .Lnext_k

    # Compute pointers to B[i][0] and B[k][0]
    # B[i][0] is at B + i*n
    movq    %r12, %r9
    imulq   %r15, %r9        # r9 = i * n
    leaq    (%r14,%r9,8), %rax   # rax = &B[i][0]

    # B[k][0] is at B + k*n
    movq    %r12, %r10
    imulq   %r11, %r10       # r10 = k * n
    leaq    (%r14,%r10,8), %rcx   # rcx = &B[k][0]

    # For j = 0 to n-1: B[i][j] += a_ki * B[k][j]
    movq    $0, %r8          # j counter

.Linner_j:
    leaq    (%rax,%r8,8), %rdx     # &B[i][j]
    leaq    (%rcx,%r8,8), %rsi     # &B[k][j]

    movsd   (%rsi), %xmm4           # B[k][j]
    mulsd   %xmm2, %xmm4            # a_ki * B[k][j]
    movsd   (%rdx), %xmm5           # current B[i][j]
    addsd   %xmm4, %xmm5            # B[i][j] + a_ki * B[k][j]
    movsd   %xmm5, (%rdx)           # store back

    incq    %r8
    cmpq    %r12, %r8
    jl      .Linner_j

.Lnext_k:
    incq    %r11         # k++
    cmpq    %rbx, %r11
    jl      .Linner_k

.Lscale_row:
    # Multiply B[i][j] by alpha for all j
    # B[i][0] is at B + i*n
    movq    %r12, %r9
    imulq   %r15, %r9        # r9 = i * n
    leaq    (%r14,%r9,8), %rax   # rax = &B[i][0]

    movq    $0, %r8          # j counter

.Lscale_j:
    leaq    (%rax,%r8,8), %rdx
    movsd   (%rdx), %xmm4
    mulsd   %xmm13, %xmm4       # * alpha
    movsd   %xmm4, (%rdx)

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lscale_j

    # Next i
    incq    %r15
    cmpq    %rbx, %r15
    jl      .Louter_i

.Ldone:
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
