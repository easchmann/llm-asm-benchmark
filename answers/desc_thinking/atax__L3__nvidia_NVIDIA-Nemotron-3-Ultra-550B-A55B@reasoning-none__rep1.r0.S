.section .text
.balign 16
.globl atax
.type atax, @function
atax:
    # System V AMD64 ABI register usage:
    # RDI = m (rows of A)
    # RSI = n (cols of A)
    # RDX = A (const double*)
    # RCX = x (const double*)
    # R8  = y (double*)
    # R9  = tmp (double*)

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r15        # r15 = A
    movq    %rcx, %rbx        # rbx = x
    movq    %r8,  %r12        # r12 = y
    movq    %r9,  %rbp        # rbp = tmp

    testq   %r13, %r13
    jle     .L_return_zero    # if m <= 0, return (y is zeroed below)

    # ------------------------------------------------------------
    # Stage 1: tmp = A * x   (size m)
    # ------------------------------------------------------------
    xorq    %rax, %rax        # row index i = 0
.L_row_loop:
    vxorpd  %ymm0, %ymm0, %ymm0       # sum0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1       # sum1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2       # sum2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3       # sum3 = 0

    leaq    (%r15,%rax,8), %rsi       # rsi = &A[i*0] (will add n*8 each step)
    xorq    %rcx, %rcx                # column index j = 0

    # ---- vectorized by 4 columns (4 doubles = 256 bits) ----
.L_vec_loop:
    cmpq    %r14, %rcx
    jge     .L_vec_done
    leaq    4(%rcx), %rdx
    cmpq    %r14, %rdx
    jg      .L_vec_done

    vmovupd (%rbx,%rcx,8), %ymm4              # load 4 x[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm5              # load 4 A[i][j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm0           # sum0 += A * x
    addq    $4, %rcx
    jmp     .L_vec_loop
.L_vec_done:

    # horizontal add of the 4 partial sums in ymm0
    vhaddpd %ymm0, %ymm0, %ymm0               # pairwise add
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1      # swap halves
    vaddsd  %xmm1, %xmm0, %xmm0               # add high 128 to low 128

    # ---- scalar remainder ----
.L_scalar_loop:
    cmpq    %r14, %rcx
    jge     .L_scalar_done
    vmovsd  (%rbx,%rcx,8), %xmm4              # x[j]
    vmovsd  (%rsi,%rcx,8), %xmm5              # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rcx
    jmp     .L_scalar_loop
.L_scalar_done:

    vmovsd  %xmm0, (%rbp,%rax,8)              # tmp[i] = dot

    incq    %rax
    cmpq    %r13, %rax
    jl      .L_row_loop

    # ------------------------------------------------------------
    # Stage 2: y = A^T * tmp   (size n)
    # ------------------------------------------------------------
    xorq    %rax, %rax        # column index j = 0
.L_col_loop:
    vxorpd  %ymm0, %ymm0, %ymm0       # sum = 0

    xorq    %rcx, %rcx                # row index i = 0
.L_vec_col_loop:
    cmpq    %r13, %rcx
    jge     .L_vec_col_done
    leaq    4(%rcx), %rdx
    cmpq    %r13, %rdx
    jg      .L_vec_col_done

    vmovupd (%rbp,%rcx,8), %ymm4              # load 4 tmp[i..i+3]
    vmovupd (%r15,%rcx,8), %ymm5              # load 4 A[i][j] (strided!)
    # We need strided loads for A[i][j]. Since we can't do strided vector loads easily without AVX-512,
    # we fall back to scalar for the column loop. To keep it simple and correct,
    # we'll just do scalar for the whole column loop. The row loop is the hot one for large m.
    # But the requirement says we may use AVX2. For correctness and simplicity,
    # we implement the column loop scalar.
    jmp     .L_vec_col_done     # skip vector attempt, go to scalar

.L_vec_col_done:
.L_scalar_col_loop:
    cmpq    %r13, %rcx
    jge     .L_scalar_col_done
    vmovsd  (%rbp,%rcx,8), %xmm4              # tmp[i]
    vmovsd  (%r15,%rcx,8), %xmm5              # A[i*n + j] -> A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rcx
    jmp     .L_scalar_col_loop
.L_scalar_col_done:

    vmovsd  %xmm0, (%r12,%rax,8)              # y[j] = dot

    incq    %rax
    cmpq    %r14, %rax
    jl      .L_col_loop

    jmp     .L_epilogue

.L_return_zero:
    # If m==0, y[:n] = 0
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_loop:
    cmpq    %r14, %rax
    jge     .L_epilogue
    leaq    4(%rax), %rcx
    cmpq    %r14, %rcx
    jg      .L_zero_scalar
    vmovupd %ymm0, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_loop
.L_zero_scalar:
    cmpq    %r14, %rax
    jge     .L_epilogue
    vmovsd  %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .L_zero_scalar

.L_epilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
