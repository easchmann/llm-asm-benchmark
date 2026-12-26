# atax.S — y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (double*)
    #   rcx = x (double*)
    #   r8  = y (double*)
    #   r9  = tmp (double*)

    push   %rbp
    movq   %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $8, %rsp          # alignment

    # r12 = m, r13 = n, r14 = A, r15 = x, rbx = y, rcx = tmp (but we reorder)
    movq   %rdi, %r12
    movq   %rsi, %r13
    movq   %rdx, %r14
    movq   %rcx, %r15
    movq   %r8,  %rbx
    movq   %r9,  %rcx        # tmp now in rcx

    # --- Step 1: tmp = A * x  (m elements) ---
    xorl   %r10d, %r10d      # i = 0
.Ltmp_loop:
    cmpq   %r12, %r10
    jge    .Ltmp_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0
    xorl   %r11d, %r11d          # j = 0

    # rdx = A + i*n (row pointer)
    movq   %r14, %rdx
    imulq  %r13, %r10, %rax
    leaq   (%rdx,%rax,8), %rdx

    movq   %r15, %rsi            # x pointer
    movq   %r13, %rax            # n

.Ldot_loop:
    cmpq   $0, %rax
    je     .Ldot_end

    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq   $32, %rdx
    addq   $32, %rsi
    subq   $4, %rax
    jmp    .Ldot_loop

.Ldot_end:
    # horizontal sum of ymm0 -> store to tmp[i]
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm3
    vcvtsd2ss %xmm3, %xmm3, %xmm3   # use scalar double
    vmovsd  %xmm3, (%rcx,%r10,8)

    incq    %r10
    jmp     .Ltmp_loop

.Ltmp_done:

    # --- Step 2: y = A^T * tmp  (n elements) ---
    xorl   %r10d, %r10d      # j = 0 (column index for output)
.Ly_loop:
    cmpq   %r13, %r10
    jge    .Ly_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorl   %r11d, %r11d          # i = 0

    # For each i: sum += A[i*n+j] * tmp[i]
    movq   %r14, %rdx
    movq   %rcx, %rsi            # tmp pointer

.LT_loop:
    cmpq   %r12, %r11
    jge    .LT_end

    # compute index i*n+j
    movq   %r11, %rax
    imulq  %r13, %rax
    addq   %r10, %rax
    leaq   (%rdx,%rax,8), %rdi   # &A[i*n+j]

    vmovsd (%rdi), %xmm1         # A[i][j]
    vmovsd (%rsi,%r11,8), %xmm2  # tmp[i]
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq   %r11
    jmp    .LT_loop

.LT_end:
    vmovsd %xmm0, (%rbx,%r10,8)  # y[j] = sum
    incq   %r10
    jmp    .Ly_loop

.Ly_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
