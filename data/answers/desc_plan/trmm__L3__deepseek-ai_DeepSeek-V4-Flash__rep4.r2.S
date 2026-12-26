.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: m x m unit lower triangular (row-major), B: m x n (row-major)
# B = alpha * (A^T) * B

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved regs
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rcx, %r14          # A
    movq    %r8, %r15           # B
    vmovapd %xmm0, %xmm15       # copy alpha to xmm15 (128-bit copy, fine)

    # Allocate temp matrix T on stack: size = m*n*8, aligned to 32 bytes
    movq    %r12, %rax
    imulq   %r13, %rax          # m*n
    shlq    $3, %rax            # *8
    addq    $31, %rax
    andq    $~31, %rax          # round up to multiple of 32
    subq    %rax, %rsp
    movq    %rsp, %rbx          # rbx = T base

    # Copy B into T (vectorized)
    # for i in 0..m-1:
    movq    $0, %rcx             # i = 0
.Lcopy_row_loop:
    cmpq    %r12, %rcx
    jge     .Lcopy_done

    # row offset = i * n * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax

    # B_ptr = B_base + offset, T_ptr = T_base + offset
    leaq    (%r15,%rax), %r8    # B row
    leaq    (%rbx,%rax), %r9    # T row

    # copy n doubles with AVX2 chunks of 4
    movq    $0, %rsi             # j = 0
.Lcopy_col_loop:
    cmpq    %r13, %rsi
    jge     .Lcopy_col_done

    # check if we can do 4 doubles
    movq    %r13, %rdi
    subq    %rsi, %rdi          # remaining = n - j
    cmpq    $4, %rdi
    jl      .Lcopy_scalar

    vmovupd (%r8,%rsi,8), %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)

    addq    $4, %rsi
    jmp     .Lcopy_col_loop

.Lcopy_scalar:
    vmovsd  (%r8,%rsi,8), %xmm0
    vmovsd  %xmm0, (%r9,%rsi,8)
    addq    $1, %rsi
    jmp     .Lcopy_col_loop

.Lcopy_col_done:
    incq    %rcx
    jmp     .Lcopy_row_loop

.Lcopy_done:

    # Main computation
    # for i = 0 .. m-1
    movq    $0, %rcx             # i = 0

.Li_loop:
    cmpq    %r12, %rcx
    jge     .Ldone

    # row i offset = i * n * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %r8    # B row i
    leaq    (%rbx,%rax), %r9    # T row i

    # Step A: B[i][*] = alpha * T[i][*]
    movq    $0, %rsi             # j = 0
.Linit_col_loop:
    cmpq    %r13, %rsi
    jge     .Linit_col_done

    movq    %r13, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .Linit_scalar

    # vector 4 doubles
    vmovupd (%r9,%rsi,8), %ymm0
    vbroadcastsd %xmm15, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rsi,8)

    addq    $4, %rsi
    jmp     .Linit_col_loop

.Linit_scalar:
    vmovsd  (%r9,%rsi,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rsi,8)
    addq    $1, %rsi
    jmp     .Linit_col_loop

.Linit_col_done:

    # Step B: for k = i+1 .. m-1
    leaq    1(%rcx), %rdx       # k = i+1

.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    # a = A[k][i]
    # offset = (k*m + i) * 8
    movq    %rdx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm0

    # scaled = alpha * a
    vmulsd  %xmm15, %xmm0, %xmm0   # xmm0 = alpha*a

    # broadcast scaled for vector operations
    vbroadcastsd %xmm0, %ymm3      # broadcast scaled into ymm3

    # T row k
    movq    %rdx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %r10      # T[k]

    # B row i already in r8

    # for j = 0 .. n-1
    movq    $0, %rsi               # j = 0
.Lj_col_loop:
    cmpq    %r13, %rsi
    jge     .Lj_col_done

    movq    %r13, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .Lj_scalar

    # vector 4 doubles
    vmovupd (%r10,%rsi,8), %ymm1   # T[k][j..j+3]
    vmovupd (%r8,%rsi,8), %ymm0    # B[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm2    # scaled * T[k]
    vaddpd  %ymm0, %ymm2, %ymm0    # B += ...
    vmovupd %ymm0, (%r8,%rsi,8)

    addq    $4, %rsi
    jmp     .Lj_col_loop

.Lj_scalar:
    # scalar operation for single column
    # Use xmm0 which still holds scaled (but be careful: xmm0 might be clobbered by vector ops? 
    # Actually in the scalar branch, we are not using ymm3; we can just use xmm0 as the scaled value.
    # But note: after the vector loop, xmm0 is not guaranteed to hold scaled. However, we are in the scalar
    # branch only when the remaining count < 4, so we haven't done vector ops yet. So xmm0 is still scaled.
    # But it's safer to load scaled from a local variable? We can instead use xmm3's low part.
    # Since we have broadcasted into ymm3, we can extract the low double from xmm3 using vmovsd %xmm3, %xmm2.
    vmovsd  %xmm3, %xmm2           # copy low 64 bits of xmm3 to xmm2 (this is scaled)
    vmovsd  (%r8,%rsi,8), %xmm0    # B[i][j]
    vmovsd  (%r10,%rsi,8), %xmm1   # T[k][j]
    vmulsd  %xmm1, %xmm2, %xmm1    # scaled * T[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0    # B[i][j] + scaled*T[k][j]
    vmovsd  %xmm0, (%r8,%rsi,8)    # store result

    addq    $1, %rsi
    jmp     .Lj_col_loop

.Lj_col_done:
    incq    %rdx
    jmp     .Lk_loop

.Lk_done:
    incq    %rcx
    jmp     .Li_loop

.Ldone:
    # Deallocate temp matrix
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
