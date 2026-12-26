# spmv: sparse matrix-vector multiply (CSR)
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Arguments (System V ABI, x86-64):
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y from stack (7th argument)
    # After 5 pushes, the original 8(%rsp) is now at 8+40 = 48(%rsp)
    mov     48(%rsp), %r10        # r10 = y pointer

    # rdi = nrows (outer loop counter)
    # We'll use:
    #   r12 = rowptr base
    #   r13 = col base
    #   r14 = val base
    #   r15 = x base
    #   r10 = y base
    #   rbx = i (row index)

    mov     %rdx, %r12            # r12 = rowptr
    mov     %rcx, %r13            # r13 = col
    mov     %r8,  %r14            # r14 = val
    mov     %r9,  %r15            # r15 = x

    xorl    %ebx, %ebx            # rbx = i = 0

.spmv_outer:
    # i = rbx
    # k_start = rowptr[i], k_end = rowptr[i+1]
    # rowptr is long*, so rowptr[i] is at r12 + i*8
    
    # Load k_start and k_end
    movslq  (%r12, %rbx, 8), %rax     # rax = rowptr[i] (zero-extend from long... actually they're already long)
    # Actually rowptr contains long (64-bit) values, so:
    mov     (%r12, %rbx, 8), %rax     # rax = rowptr[i]
    mov     8(%r12, %rbx, 8), %rsi    # rsi = rowptr[i+1]
    
    # Reset sum to 0.0
    xorpd   %xmm0, %xmm0

.spmv_inner:
    cmp     %rsi, %rax
    jge     .spmv_store

    # k = rax
    # col_k = col[k] = *(col + k)
    mov     (%r13, %rax, 8), %r11     # r11 = col[k]
    
    # x_col = x[col_k] = *(x + col_k)
    movsd   (%r15, %r11, 8), %xmm1    # xmm1 = x[col[k]]
    
    # val_k = val[k]
    movsd   (%r14, %rax, 8), %xmm2    # xmm2 = val[k]
    
    # sum += val_k * x_col
    mulsd   %xmm1, %xmm2              # xmm2 = val[k] * x[col[k]]
    addsd   %xmm2, %xmm0              # xmm0 += ...
    
    incq    %rax
    jmp     .spmv_inner

.spmv_store:
    # Store y[i] = sum
    # y[i] is at r10 + i*8
    movsd   %xmm0, (%r10, %rbx, 8)
    
    # Advance to next row
    incq    %rbx
    cmpq    %rbx, %rdi
    jl      .spmv_outer

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size spmv, .-spmv
