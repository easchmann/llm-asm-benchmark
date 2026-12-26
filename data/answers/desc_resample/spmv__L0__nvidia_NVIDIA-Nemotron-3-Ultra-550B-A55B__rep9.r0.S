# spmv.s - Sparse matrix-vector multiplication (CSR format)
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col, R8 = val, R9 = x
#   y is at 8(%rsp) on entry.

.section .text
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved RBX (used for nrows)
    pushq   %rbx

    # Load arguments into registers
    movq    %rdi, %rbx          # RBX = nrows
    movq    16(%rsp), %r11      # R11 = y (after push, y is at 16(%rsp))
    xorq    %r10, %r10          # R10 = i (row index) = 0

    # RDX = rowptr, RCX = col, R8 = val, R9 = x (already in place)

.Louter:
    cmpq    %r10, %rbx          # if i >= nrows, exit
    jge     .Lend

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx,%r10,8), %rax     # RAX = start index (k)
    movq    8(%rdx,%r10,8), %rsi    # RSI = end index (exclusive)

    cmpq    %rax, %rsi
    je      .Lempty_row             # empty row

    xorpd   %xmm0, %xmm0            # accumulator = 0.0

.Linner:
    # Load column index col[k]
    movq    (%rcx,%rax,8), %rdi     # RDI = col[k]
    # Load val[k]
    movsd   (%r8,%rax,8), %xmm1     # XMM1 = val[k]
    # Load x[col[k]]
    movsd   (%r9,%rdi,8), %xmm2     # XMM2 = x[col[k]]

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax                    # k++
    cmpq    %rax, %rsi
    jne     .Linner

    # Store result y[i]
    movsd   %xmm0, (%r11,%r10,8)
    jmp     .Lnext_row

.Lempty_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r10,8)

.Lnext_row:
    incq    %r10                    # i++
    jmp     .Louter

.Lend:
    popq    %rbx
    ret

.size spmv, .-spmv
