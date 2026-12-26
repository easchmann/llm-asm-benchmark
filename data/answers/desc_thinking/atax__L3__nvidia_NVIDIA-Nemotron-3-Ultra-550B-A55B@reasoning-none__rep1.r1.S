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

    leaq    (%r15,%rax,8), %rsi       # rsi = &A[i*n] (base of row i)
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
    # Zero y array first
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_y_zero_loop:
    cmpq    %r14, %rax
    jge     .L_y_zero_done
    leaq    4(%rax), %rcx
    cmpq    %r14, %rcx
    jg      .L_y_zero_scalar
    vmovupd %ymm0, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L_y_zero_loop
.L_y_zero_scalar:
    cmpq    %r14, %rax
    jge     .L_y_zero_done
    vmovsd  %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .L_y_zero_scalar
.L_y_zero_done:

    xorq    %rax, %rax        # row index i = 0
.L_row_loop2:
    # Load tmp[i] once per row
    vmovsd  (%rbp,%rax,8), %xmm15             # tmp[i]
    vbroadcastsd %xmm15, %ymm15               # broadcast to all 4 lanes

    leaq    (%r15,%rax,8), %rsi               # rsi = &A[i*n] (base of row i)
    xorq    %rcx, %rcx                        # column index j = 0

    # ---- vectorized by 4 columns ----
.L_vec_loop2:
    cmpq    %r14, %rcx
    jge     .L_vec_done2
    leaq    4(%rcx), %rdx
    cmpq    %r14, %rdx
    jg      .L_vec_done2

    vmovupd (%r12,%rcx,8), %ymm0              # load 4 y[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm4              # load 4 A[i][j..j+3]
    vfmadd231pd %ymm15, %ymm4, %ymm0          # y += tmp[i] * A[i][j..j+3]
    vmovupd %ymm0, (%r12,%rcx,8)              # store 4 y[j..j+3]
    addq    $4, %rcx
    jmp     .L_vec_loop2
.L_vec_done2:

    # ---- scalar remainder ----
.L_scalar_loop2:
    cmpq    %r14, %rcx
    jge     .L_scalar_done2
    vmovsd  (%r12,%rcx,8), %xmm0              # y[j]
    vmovsd  (%rsi,%rcx,8), %xmm4              # A[i][j]
    vfmadd231sd %xmm15, %xmm4, %xmm0          # y += tmp[i] * A[i][j]
    vmovsd  %xmm0, (%r12,%rcx,8)              # store y[j]
    incq    %rcx
    jmp     .L_scalar_loop2
.L_scalar_done2:

    incq    %rax
    cmpq    %r13, %rax
    jl      .L_row_loop2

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
