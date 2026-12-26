.section .text
.globl trmv
.type trmv, @function
trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    # Copy arguments to caller-saved registers for convenience
    movq    %rdi, %r9                 # %r9 = n
    movq    %rsi, %r10                # %r10 = current row pointer (starts at L)
    movq    %rdx, %r11                # %r11 = x base pointer
    # %rcx = y base pointer (keep in %rcx)

    # Precompute row stride in bytes: n * 8
    movq    %r9, %rdi
    shlq    $3, %rdi                  # %rdi = n * 8

    xorq    %r8, %r8                  # %r8 = i = 0

    testq   %r9, %r9
    jle     .L_done                   # n >= 1 per spec, but handle n<=0 safely

.L_outer_loop:
    # Limit for this row: i + 1 elements (indices 0..i)
    leaq    1(%r8), %rsi              # %rsi = limit = i + 1

    # Vector limit: largest multiple of 4 <= limit
    movq    %rsi, %rdx
    andq    $-4, %rdx                 # %rdx = vector_limit

    # Zero vector accumulator (4 partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rax, %rax                # %rax = j = 0

    testq   %rdx, %rdx
    jz      .L_scalar_loop            # Skip vector loop if vector_limit == 0

.L_vector_loop:
    # Load 4 doubles from current row and x
    vmovupd (%r10, %rax, 8), %ymm1    # L[i][j..j+3]
    vmovupd (%r11, %rax, 8), %ymm2    # x[j..j+3]

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L_vector_loop

.L_scalar_loop:
    # Horizontal sum of the 4 partial sums in ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1     # High 128 bits (elements 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0       # Add to low 128 bits (elements 0,1)
    vhaddpd %xmm0, %xmm0, %xmm0       # Sum the two doubles in low 128 bits

    # Process remaining elements (if any) with scalar code
    cmpq    %rsi, %rax
    jge     .L_store_result

.L_scalar_iter:
    vmovsd  (%r10, %rax, 8), %xmm1    # L[i][j]
    vmovsd  (%r11, %rax, 8), %xmm2    # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # Accumulate into low qword of xmm0
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .L_scalar_iter

.L_store_result:
    vmovsd  %xmm0, (%rcx, %r8, 8)     # y[i] = sum

    # Advance to next row
    incq    %r8
    addq    %rdi, %r10                # row pointer += n*8
    cmpq    %r9, %r8
    jl      .L_outer_loop

.L_done:
    ret
.size trmv, .-trmv
