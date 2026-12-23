# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Args (SysV):
#   rdi = nrows
#   rsi = ncols (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) at entry = y (7th arg, on stack)

    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    # Stack now: after 6 pushes (48 bytes) + return address (8 bytes) = 56
    # y (7th arg) is at [rsp + 56]
    movq    56(%rsp), %rbp      # rbp = y pointer (kept for whole function)

    movq    %rdi, %r11          # r11 = nrows
    movq    %rdx, %r10          # r10 = rowptr
    movq    %rcx, %r12          # r12 = col
    movq    %r8,  %r13          # r13 = val
    movq    %r9,  %r14          # r14 = x

    xorq    %r15, %r15          # r15 = i (row index)
    testq   %r11, %r11
    jle     .Ldone

    movq    (%r10), %rbx        # rbx = rowptr[0] = start of current row

.Lrow_loop:
    cmpq    %r11, %r15
    jge     .Ldone

    movq    8(%r10,%r15,8), %r9    # r9 = rowptr[i+1] = end of current row
    # rbx = start, r9 = end

    vxorpd  %xmm1, %xmm1, %xmm1    # scalar accumulator = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = 0.0 (4 doubles)

    movq    %r9, %rax
    subq    %rbx, %rax             # rax = count = end - start
    testq   %rax, %rax
    jle     .Lrow_store

    movq    %rax, %rsi             # rsi = total count (nonzeros in this row)
    movq    %rax, %r8
    andq    $-4, %r8                # r8 = count rounded down to multiple of 4
    xorq    %rcx, %rcx              # rcx = k = 0, loop index within row

    cmpq    %r8, %rcx
    jge     .Lscalar_tail_init

.Lvec_loop:
    leaq    (%rbx,%rcx), %rdx       # rdx = j = start + k

    vmovupd (%r13,%rdx,8), %ymm2    # val[j..j+3]
    vmovdqu (%r12,%rdx,8), %ymm3    # col[j..j+3] as 4 x 64-bit ints

    vmovq   %xmm3, %rax             # idx0
    vpextrq $1, %xmm3, %r9          # idx1  (r9 was "end" but we don't need it until loop condition check, saved in r8/rsi)
    vextracti128 $1, %ymm3, %xmm4
    vmovq   %xmm4, %rdi             # idx2
    vpextrq $1, %xmm4, %rdx         # idx3  (rdx no longer needed, j already used)

    vmovsd  (%r14,%rax,8), %xmm5
    vmovsd  (%r14,%r9,8),  %xmm6
    vmovsd  (%r14,%rdi,8), %xmm7
    vmovsd  (%r14,%rdx,8), %xmm8

    vunpcklpd %xmm6, %xmm5, %xmm5   # xmm5 = [x0, x1]
    vunpcklpd %xmm8, %xmm7, %xmm7   # xmm7 = [x2, x3]
    vinsertf128 $1, %xmm7, %ymm5, %ymm5   # ymm5 = [x0,x1,x2,x3]

    vfmadd231pd %ymm2, %ymm5, %ymm0

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

.Lscalar_tail_init:
    movq    %rsi, %r8               # r8 = total count (bound for tail loop)

.Lscalar_tail_loop:
    cmpq    %r8, %rcx
    jge     .Lrow_store
    leaq    (%rbx,%rcx), %rdx       # j = start + k
    movq    (%r12,%rdx,8), %rax     # col[j]
    vmovsd  (%r13,%rdx,8), %xmm3    # val[j]
    vmovsd  (%r14,%rax,8), %xmm4    # x[col[j]]
    vfmadd231sd %xmm4, %xmm3, %xmm1
    incq    %rcx
    jmp     .Lscalar_tail_loop

.Lrow_store:
    vmovsd  %xmm1, (%rbp,%r15,8)
    movq    8(%r10,%r15,8), %rbx    # next row's start = rowptr[i+1]
    incq    %r15
    jmp     .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
