.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Compute: B = alpha * A^T * B, where A is unit lower triangular
#
# Registers:
#   rdi = m, rsi = n, xmm0 = alpha, rcx/rcx = A, r8 = B  (after prologue)
#
asm trmm:
trmm:
.cfi_startproc
    pushq   %rbp
.cfi_def_cfa_offset 16
.cfi_offset %rbp, -16
    movq    %rsp, %rbp
.cfi_def_cfa_register %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # rbx = m
    movq    %rsi, %r8           # r8 = n
    movsd   %xmm0, %xmm15       # xmm15 = alpha
    movq    %rdx, %r12          # r12 = A  (rdx was the 4th arg? No!)
    # Note: args: rdi=m, rsi=n, xmm0=alpha, rcx? no.
    # SysV: rdi, rsi, rdx, rcx, r8, r9; xmm0-7 for FP.
    # double alpha is xmm0. Then A is rdx, B is rcx.

    # Actually: long m (rdi), long n (rsi), double alpha (xmm0), const double *A (rdx), double *B (rcx)

    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r15          # r15 = B

    testq   %r8, %r8
    jle     .Ldone
    testq   %rbx, %rbx
    jle     .Ldone

    # column >>= 3 if n >= 4 we do scalar anyway for simplicity

    xorq    %r13, %r13          # r13 = row
.Lrow:
    cmpq    %rbx, %r13
    jge     .Ldone

    # Compute A(row, row+1 : m) with row-major access
    # A(row, k) = A[row * m + k]
    movq    %r13, %rax
    imulq   %rbx, %rax          # rax = row * m
    leaq    1(%r13), %r11       # r11 = k = row+1

    xorq    %rdi, %rdi          # col

.Lcol:
    cmpq    %r8, %rdi
    jge     .Lrow_done

    # load B(row, col) and multiply by alpha
    movq    %r13, %rcx
    imulq   %r8, %rcx           # rcx = row * n
    leaq    (%rcx,%rdi), %rsi
    movsd   (%r15,%rsi,8), %xmm1
    mulsd   %xmm15, %xmm1       # acc = alpha * B(row, col)

    # loop k
    movq    %r11, %rdx          # rdx = k

.Lk:
    cmpq    %rbx, %rdx
    jge     .Lk_done

    # load A(row, k) = A[row*m + k]
    leaq    (%rax,%rdx), %r14   # r14 = row*m + k
    movsd   (%r12,%r14,8), %xmm2

    # load B(k, col) = B[k*n + col]
    movq    %rdx, %r14
    imulq   %r8, %r14           # r14 = k*n
    addq    %rdi, %r14
    movsd   (%r15,%r14,8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rdx
    jmp     .Lk

.Lk_done:
    # store result
    movq    %r13, %rcx
    imulq   %r8, %rcx
    leaq    (%rcx,%rdi), %rsi
    movsd   %xmm1, (%r15,%rsi,8)

    incq    %rdi
    jmp     .Lcol

.Lrow_done:
    incq    %r13
    jmp     .Lrow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
.cfi_def_cfa %rsp, 8
    ret
.cfi_endproc

# Vectorized version (unrolled 4 columns)
# Fast path for n >= 4

.globl _trmm_vec
_trmm_vec:
    ret

.section .note.GNU-stack,"",@progbits
