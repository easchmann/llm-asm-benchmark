# spmv -- sparse matrix (CSR) times dense vector
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   rdi = nrows
#   rsi = ncols            (not needed)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y  (7th argument on the stack)

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    # Save callee-saved registers we use.
    # After 5 pushes: return address at [rsp+40], so y is at [rsp+8+40] = [rsp+48].
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov  rbx,  rcx             # rbx = col base pointer
    mov  r12,  r8              # r12 = val base pointer
    mov  r13,  [rsp+48]        # r13 = y output pointer (advances 8 bytes per row)
    mov  rsi,  rdx             # rsi = rowptr cursor (points at rowptr[i])
    # rdi = rows remaining, r9 = x pointer

.Lrow_loop:
    mov  rax, [rsi]            # rax = rowptr[i]     (start index of row i)
    mov  r10, [rsi+8]          # r10 = rowptr[i+1]   (end index of row i)
    sub  r10, rax              # r10 = number of nonzeros in row i
    shl  rax, 3                # byte offset of first nonzero
    lea  r14, [rbx+rax]        # r14 = &col[rowptr[i]]
    lea  r15, [r12+rax]        # r15 = &val[rowptr[i]]

    vxorpd xmm0, xmm0, xmm0    # accumulator = 0

    test r10, r10
    je   .Lstore               # empty row: y[i] = 0

.Linner:
    mov  rdx, [r14]            # rdx = col[k] (column index)
    add  r14, 8
    vmovsd xmm1, [r15]         # xmm1 = val[k]
    add  r15, 8
    vmulsd xmm1, xmm1, [r9+rdx*8]   # xmm1 = val[k] * x[col[k]]
    vaddsd xmm0, xmm0, xmm1    # accumulate
    dec  r10
    jne  .Linner

.Lstore:
    vmovsd [r13], xmm0         # y[i] = row sum
    add  r13, 8
    add  rsi, 8                # advance rowptr cursor
    dec  rdi
    jne  .Lrow_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size spmv, .-spmv
