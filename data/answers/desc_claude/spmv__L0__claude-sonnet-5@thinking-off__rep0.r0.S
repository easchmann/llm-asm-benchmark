# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = nrows
#   rsi = ncols   (unused directly in computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] (after push) = y  -> need to load from stack since 7th arg
#
# We'll move args to stable registers because rdi/rsi etc. get clobbered
# by usage; keep nrows, rowptr, col, val, x, y in callee-saved regs.

.globl spmv
.text
.type spmv, @function
spmv:
    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Load 7th argument (y) from stack (above the 6 pushed-saved regs + return addr)
    # Stack layout after 6 pushes: [rsp+0]=rbp,.. up to [rsp+48]=return addr, [rsp+56]=y
    movq 56(%rsp), %r11        # y pointer

    # Assign to stable registers:
    # rdi = nrows -> keep in r12
    # rdx = rowptr -> keep in r13
    # rcx = col    -> keep in r14
    # r8  = val    -> keep in r15
    # r9  = x      -> keep in rbp
    # r11 = y      -> keep in rbx
    movq %rdi, %r12
    movq %rdx, %r13
    movq %rcx, %r14
    movq %r8,  %r15
    movq %r9,  %rbp
    movq %r11, %rbx

    xorq %rax, %rax            # i = 0  (row index)

    # Load rowptr[0] into r10 (start of first row)
    movq (%r13), %r10

.row_loop:
    cmpq %r12, %rax
    jge .done

    movq %r10, %rcx             # k = rowptr[i]
    movq 8(%r13,%rax,8), %r10   # next = rowptr[i+1]  (also will be start for next iter)

    vxorpd %xmm0, %xmm0, %xmm0  # scalar accumulator (low 64 bits of xmm0)
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator (4 doubles)

    movq %r10, %r9              # end = rowptr[i+1]
    movq %rcx, %r8              # k

    # process 4-at-a-time while (end - k) >= 4
.inner_vec:
    movq %r9, %rdx
    subq %r8, %rdx
    cmpq $4, %rdx
    jl .inner_scalar_prep

    # load 4 column indices
    movq (%r14,%r8,8), %rsi
    movq 8(%r14,%r8,8), %rdi
    movq 16(%r14,%r8,8), %rdx
    movq 24(%r14,%r8,8), %rcx

    vmovsd (%rbp,%rsi,8), %xmm2
    vmovsd (%rbp,%rdi,8), %xmm3
    vmovsd (%rbp,%rdx,8), %xmm4
    vmovsd (%rbp,%rcx,8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2   # xmm2 = [x0, x1]
    vunpcklpd %xmm5, %xmm4, %xmm4   # xmm4 = [x2, x3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2   # ymm2 = [x0,x1,x2,x3]

    vmovupd (%r15,%r8,8), %ymm3      # val[k..k+3]

    vfmadd231pd %ymm3, %ymm2, %ymm1  # ymm1 += val * xvals

    addq $4, %r8
    jmp .inner_vec

.inner_scalar_prep:
    # reduce ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.inner_scalar:
    cmpq %r9, %r8
    jge .store_y

    movq (%r14,%r8,8), %rsi     # col index
    vmovsd (%r15,%r8,8), %xmm2  # val[k]
    vmovsd (%rbp,%rsi,8), %xmm3 # x[col]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    incq %r8
    jmp .inner_scalar

.store_y:
    vmovsd %xmm0, (%rbx,%rax,8)

    incq %rax
    jmp .row_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
