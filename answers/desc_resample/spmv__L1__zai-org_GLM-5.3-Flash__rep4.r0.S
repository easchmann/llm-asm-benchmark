# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y[i] = sum_k val[k]*x[col[k]]
# over k in [rowptr[i], rowptr[i+1]).
#
# Uses AVX2: the inner accumulation is done 4 doubles at a time with an
# AVX2 vaddpd/vmulpd pipeline, and a scalar tail handles any remaining
# nonzeros. Column indices are 64-bit (long), so the x[] lookups are
# done with individual 64-bit index extractions and vinsertf128 in
# order to build the 4-lane x vector.

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    # Register assignment:
    #   r10 = nrows
    #   r11 = rowptr
    #   r12 = col
    #   r13 = val
    #   r14 = x
    #   r15 = y
    #   rax = row index i
    #   rbx = running nonzero index k
    #   rdi = end of current row (rowptr[i+1])
    #   rsi, rdx = scratch
    #   ymm0 = 4-lane accumulator

    mov   %rdi, %r10            # nrows
    mov   %rdx, %r11            # rowptr
    mov   %rcx, %r12            # col
    mov   %r8,  %r13            # val
    mov   %r9,  %r14            # x
    mov   16(%rbp), %r15        # y (8(%rbp) is the return address)

    xor   %eax, %eax            # i = 0
    mov   (%r11), %rbx          # k = rowptr[0]
    vpxor %xmm0, %xmm0, %xmm0

.Lrowloop:
    cmp   %r10, %rax
    jge   .Ldone
    mov   8(%r11,%rax,8), %rdi  # end = rowptr[i+1]
    vpxor %xmm0, %xmm0, %xmm0   # acc = {0,0,0,0}

.Lwide:
    mov   %rdi, %rsi
    sub   %rbx, %rsi            # remaining = end - k
    cmp   $4, %rsi
    jl    .Ltail

    vmovdqu (%r12,%rbx,8), %ymm1    # 4 column indices (64-bit each)

    # gather x[col[k]]   and   x[col[k+1]]
    vpextrq $0, %xmm1, %rdx
    vpextrq $1, %xmm1, %rsi
    vmovsd  (%r14,%rdx,8), %xmm2
    vmovsd  (%r14,%rsi,8), %xmm3
    vunpcklpd %xmm3, %xmm2, %xmm2   # xmm2 = { x[col[k]], x[col[k+1]] }

    # gather x[col[k+2]] and   x[col[k+3]]
    vextracti128 $1, %ymm1, %xmm4
    vpextrq $0, %xmm4, %rdx
    vpextrq $1, %xmm4, %rsi
    vmovsd  (%r14,%rdx,8), %xmm5
    vmovsd  (%r14,%rsi,8), %xmm6
    vunpcklpd %xmm6, %xmm5, %xmm5   # xmm5 = { x[col[k+2]], x[col[k+3]] }

    vinsertf128 $1, %xmm5, %ymm2, %ymm2  # ymm2 = {x0,x1,x2,x3}
    vmulpd  (%r13,%rbx,8), %ymm2, %ymm1  # ymm1 = x-values * val[k..k+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # acc += products

    add   $4, %rbx
    jmp   .Lwide

.Ltail:
    cmp   %rdi, %rbx
    jge   .Lstore
    mov   (%r12,%rbx,8), %rdx      # column index
    vmovsd (%r14,%rdx,8), %xmm1    # x[col[k]]
    vmulsd (%r13,%rbx,8), %xmm1, %xmm1   # *= val[k]
    vaddsd %xmm1, %xmm0, %xmm0           # acc += product
    inc   %rbx
    jmp   .Ltail

.Lstore:
    vmovsd %xmm0, (%r15,%rax,8)    # y[i] = acc (low 64 bits of ymm0)
    inc   %rax
    jmp   .Lrowloop

.Ldone:
    vzeroupper
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret
    .size spmv, .-spmv
