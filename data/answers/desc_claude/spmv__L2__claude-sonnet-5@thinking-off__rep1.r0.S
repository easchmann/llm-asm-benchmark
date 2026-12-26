# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = nrows
#   rsi = ncols (unused numerically, just a bound - not needed in computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] (after push) = y  -- actually y is 7th arg, passed on stack
#
# 7th integer argument "y" is on the stack at [rsp+8] on entry (after return addr).

    .text
    .globl spmv
    .type spmv,@function
spmv:
    # Save registers we need
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # y is the 7th argument, on stack. At entry to spmv (before pushes),
    # return address is at [rsp], 7th arg at [rsp+8].
    # We've pushed 6 registers (48 bytes), so now:
    # [rsp+48] = return address, [rsp+56] = y
    movq    56(%rsp), %rbp        # rbp = y

    # Rename for clarity
    movq    %rdi, %r14            # r14 = nrows
    movq    %rdx, %r15            # r15 = rowptr
    movq    %rcx, %r12            # r12 = col
    movq    %r8,  %r13            # r13 = val
    movq    %r9,  %rbx            # rbx = x

    xor     %r10, %r10            # r10 = row index i = 0

    testq   %r14, %r14
    jle     .Ldone

.Lrow_loop:
    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r15,%r10,8), %r8    # r8 = start
    movq    8(%r15,%r10,8), %r9   # r9 = end

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    xorpd   %xmm1, %xmm1          # scalar accumulator

    movq    %r8, %rcx             # rcx = current nnz index

    # compute count = end - start
    movq    %r9, %rax
    subq    %r8, %rax             # rax = count
    jle     .Lrow_scalar_done     # if count <= 0, no nonzeros

    # vectorized loop: process 4 at a time
    movq    %rax, %r11
    andq    $-4, %r11             # r11 = count rounded down to multiple of 4
    testq   %r11, %r11
    jz      .Lrow_vec_done

    xor     %r8, %r8              # r8 = loop counter (0..r11 step 4)
.Lvec_loop:
    # load 4 column indices
    movq    (%r12,%rcx,8), %rdx       # col[k]
    movq    8(%r12,%rcx,8), %rsi
    movq    16(%r12,%rcx,8), %rdi
    movq    24(%r12,%rcx,8), %rax

    # gather x values manually (no gather instruction needed, use loads)
    vmovsd  (%rbx,%rdx,8), %xmm2
    vmovsd  (%rbx,%rsi,8), %xmm3
    vmovsd  (%rbx,%rdi,8), %xmm4
    vmovsd  (%rbx,%rax,8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2      # xmm2 = [x_rdx, x_rsi]
    vunpcklpd %xmm5, %xmm4, %xmm4      # xmm4 = [x_rdi, x_rax]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # ymm2 = [x_rdx, x_rsi, x_rdi, x_rax]

    # load 4 val entries
    vmovupd (%r13,%rcx,8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm0    # ymm0 += ymm2 * ymm3

    addq    $4, %rcx
    addq    $4, %r8
    cmpq    %r11, %r8
    jb      .Lvec_loop

.Lrow_vec_done:
    # horizontal sum of ymm0 into xmm1 (add to existing xmm1 which is 0)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0        # xmm0 = low128 + high128 (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add -> xmm0[0] = sum
    vaddsd  %xmm0, %xmm1, %xmm1

.Lrow_scalar_done:
    # remaining scalar tail: from rcx to r9 (end)
.Lscalar_loop:
    cmpq    %r9, %rcx
    jae     .Lrow_store

    movq    (%r12,%rcx,8), %rdx        # column index
    vmovsd  (%rbx,%rdx,8), %xmm2        # x[col]
    vmovsd  (%r13,%rcx,8), %xmm3        # val[k]
    vfmadd231sd %xmm3, %xmm2, %xmm1     # xmm1 += xmm2*xmm3

    incq    %rcx
    jmp     .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm1, (%rbp,%r10,8)

    incq    %r10
    cmpq    %r14, %r10
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv,.-spmv
