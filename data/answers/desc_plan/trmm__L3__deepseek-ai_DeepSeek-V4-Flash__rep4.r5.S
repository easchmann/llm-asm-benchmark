.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * (A^T) * B where A is unit lower triangular (m×m), B is (m×n)
# Register usage:
#   %r12 = m
#   %r13 = n
#   %r14 = A
#   %r15 = B
#   %rbx = T (temporary matrix)
#   %xmm15 = alpha

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rcx, %r14          # A
    movq    %r8, %r15           # B
    vmovsd  %xmm0, %xmm15       # alpha

    # Allocate temporary matrix T: size = m*n*8 bytes
    movq    %r12, %rax
    imulq   %r13, %rax          # m*n
    shlq    $3, %rax            # *8
    addq    $31, %rax
    andq    $~31, %rax          # align to 32
    subq    %rax, %rsp
    movq    %rsp, %rbx          # T = rsp

    # Copy B to T
    xorq    %rcx, %rcx          # i = 0
.copy_row_loop:
    cmpq    %r12, %rcx
    jge     .copy_done

    # Compute row offset: i*n*8
    movq    %rcx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax

    # B_row = B + offset, T_row = T + offset
    leaq    (%r15,%rax), %r8    # B row pointer
    leaq    (%rbx,%rax), %r9    # T row pointer

    # Copy n doubles
    xorq    %rsi, %rsi          # j = 0
.copy_col_loop:
    cmpq    %r13, %rsi
    jge     .copy_col_done

    # Check if we can do 4 at a time
    movq    %r13, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .copy_scalar

    vmovupd (%r8,%rsi,8), %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .copy_col_loop

.copy_scalar:
    vmovsd  (%r8,%rsi,8), %xmm0
    vmovsd  %xmm0, (%r9,%rsi,8)
    incq    %rsi
    jmp     .copy_col_loop

.copy_col_done:
    incq    %rcx
    jmp     .copy_row_loop

.copy_done:

    # Main computation
    xorq    %rcx, %rcx          # i = 0
.main_i_loop:
    cmpq    %r12, %rcx
    jge     .done

    # Compute row i offset
    movq    %rcx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax

    # B_row_i and T_row_i pointers
    leaq    (%r15,%rax), %r8    # B[i]
    leaq    (%rbx,%rax), %r9    # T[i]

    # Initialize B[i][*] = alpha * T[i][*]
    xorq    %rsi, %rsi          # j = 0
.init_col_loop:
    cmpq    %r13, %rsi
    jge     .init_col_done

    movq    %r13, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .init_scalar

    # Vector: load T[i][j..j+3], multiply by alpha, store to B[i][j..j+3]
    vmovupd (%r9,%rsi,8), %ymm0
    vbroadcastsd %xmm15, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .init_col_loop

.init_scalar:
    vmovsd  (%r9,%rsi,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rsi,8)
    incq    %rsi
    jmp     .init_col_loop

.init_col_done:

    # Process k = i+1 to m-1
    leaq    1(%rcx), %rdx       # k = i+1
.k_loop:
    cmpq    %r12, %rdx
    jge     .k_done

    # Get scalar a = A[k][i]
    movq    %rdx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm0

    # scaled = alpha * a
    vmulsd  %xmm15, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm3

    # T[k] row pointer
    movq    %rdx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %r10   # T[k]

    # Add scaled * T[k][*] to B[i][*]
    xorq    %rsi, %rsi          # j = 0
.col_loop:
    cmpq    %r13, %rsi
    jge     .col_done

    movq    %r13, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .col_scalar

    # Vector operation: B[i][j..j+3] += scaled * T[k][j..j+3]
    vmovupd (%r10,%rsi,8), %ymm1   # T[k][j..j+3]
    vmovupd (%r8,%rsi,8), %ymm0    # B[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm2    # scaled * T[k][j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm0    # B[i][j..j+3] + scaled*T[k][j..j+3]
    vmovupd %ymm0, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .col_loop

.col_scalar:
    # Scalar operation for single column
    vmovsd  %xmm3, %xmm2, %xmm2    # xmm2 = scaled
    vmovsd  (%r8,%rsi,8), %xmm0    # B[i][j]
    vmovsd  (%r10,%rsi,8), %xmm1   # T[k][j]
    vmulsd  %xmm1, %xmm2, %xmm1    # scaled * T[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0    # B[i][j] + scaled*T[k][j]
    vmovsd  %xmm0, (%r8,%rsi,8)
    incq    %rsi
    jmp     .col_loop

.col_done:
    incq    %rdx
    jmp     .k_loop

.k_done:
    incq    %rcx
    jmp     .main_i_loop

.done:
    # Free temporary matrix
    movq    %r12, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    $31, %rax
    andq    $~31, %rax
    addq    %rax, %rsp

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
