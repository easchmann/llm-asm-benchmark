    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               # local space

    # Store arguments in callee-saved registers
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %rbx              # rbx = x
    movq    %r8,  %r15              # r15 = y
    movq    %r9,  -8(%rbp)          # store tmp pointer

    # ---- Step 1: tmp = A * x (vector of length m) ----
    xorq    %rax, %rax              # i = 0
.Ltmp_loop:
    cmpq    %r12, %rax
    jge     .Ltmp_done

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0
    xorq    %rcx, %rcx              # j = 0

    # Row i of A starts at r14 + i*n*8
    movq    %r13, %r10
    imulq   %rax, %r10              # i * n
    shlq    $3, %r10                # *8 for double
    leaq    (%r14,%r10), %r11       # row pointer

.Ldot_loop:
    cmpq    %r13, %rcx
    jge     .Ldot_done

    # Check if we can do 4-wide AVX load (j+3 < n)
    leaq    4(%rcx), %rdx
    cmpq    %r13, %rdx
    jg      .Ldot_scalar

    vmovupd (%r11,%rcx,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm2    # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 # acc += A*x
    addq    $4, %rcx
    jmp     .Ldot_loop

.Ldot_scalar:
    vmovsd  (%r11,%rcx,8), %xmm1
    vmovsd  (%rbx,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rcx
    jmp     .Ldot_loop

.Ldot_done:
    # Horizontal sum of ymm0 (4 doubles) into one double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -16(%rbp)        # store scalar result

    # Store to tmp[rax]
    movq    -8(%rbp), %rdx
    movsd   -16(%rbp), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)

    incq    %rax
    jmp     .Ltmp_loop

.Ltmp_done:

    # ---- Step 2: y = A^T * tmp (length n) ----
    xorq    %rax, %rax              # i = 0 (column index)
.Ly_loop:
    cmpq    %r13, %rax
    jge     .Ly_done

    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0
    xorq    %rcx, %rcx              # j = 0 (row index)

.Ly_inner_scalar:
    cmpq    %r12, %rcx
    jge     .Ly_inner_done

    # A[j][i] = A + (j*n + i)*8
    movq    %r13, %r10
    imulq   %rcx, %r10              # j*n
    addq    %rax, %r10              # + i
    shlq    $3, %r10                # *8
    movsd   (%r14,%r10), %xmm1      # A[j][i]

    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm2    # tmp[j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0            # acc += A[j][i]*tmp[j]

    incq    %rcx
    jmp     .Ly_inner_scalar

.Ly_inner_done:
    movsd   %xmm0, (%r15,%rax,8)    # y[i] = acc
    incq    %rax
    jmp     .Ly_loop

.Ly_done:

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   atax, .-atax
