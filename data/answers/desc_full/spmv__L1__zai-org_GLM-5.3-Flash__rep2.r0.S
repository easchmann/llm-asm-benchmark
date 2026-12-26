# spmv -- sparse matrix (CSR) times dense vector, x86-64 GNU assembly (AT&T syntax)
# System V ABI: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [stack]=y
# Vectorized: processes 4 nonzeros per iteration using AVX (no gather, no FMA needed).

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
                        # after 6 pushes: return address at 48(%rsp), y at 56(%rsp)
    movq    %rdx, %r14          # r14 = rowptr (current pointer, advances per row)
    movq    %rcx, %r13          # r13 = col (base)
    movq    %r8,  %r12          # r12 = val (base)
    movq    %r9,  %rbx          # rbx = x (base)
    movq    %rdi, %r15          # r15 = nrows
    shlq    $3,  %r15
    addq    %r14, %r15          # r15 = rowptr + 8*nrows  (rend)
    movq    56(%rsp), %rbp      # rbp = y (current pointer, advances per row)

.Lrow_loop:
    cmpq    %r15, %r14
    je      .Ldone
    movq    (%r14), %rcx        # rcx = rowptr[i]    (start index)
    movq    8(%r14), %rsi       # rsi = rowptr[i+1]  (end index)
    addq    $8, %r14            # advance rowptr
    subq    %rcx, %rsi          # rsi = number of nonzeros in this row
    vxorpd  %xmm3, %xmm3, %xmm3 # accumulator (VEX.128 also zeroes upper lanes -> ymm3 = 0)
    leaq    (%r13,%rcx,8), %rax # rax = col + start
    leaq    (%r12,%rcx,8), %rdx # rdx = val + start
    movq    %rsi, %rcx          # rcx = count of remaining nonzeros
    cmpq    $4, %rcx
    jb      .Ltail

    # ---- main vector loop: 4 nonzeros per iteration ----
.Lvec_loop:
    movq    (%rax), %r8         # col[k+0]
    movq    8(%rax), %r9        # col[k+1]
    movq    16(%rax), %r10      # col[k+2]
    movq    24(%rax), %r11      # col[k+3]
    vmovsd  (%rbx,%r8,8), %xmm1     # x[col[k+0]]
    vmovhpd (%rbx,%r9,8), %xmm1, %xmm1   # + x[col[k+1]] in high half
    vmovsd  (%rbx,%r10,8), %xmm2    # x[col[k+2]]
    vmovhpd (%rbx,%r11,8), %xmm2, %xmm2  # + x[col[k+3]] in high half
    vinsertf128 $1, %xmm2, %ymm1, %ymm1  # ymm1 = x[col[k]], #B#x[col[k+3]]
    vmovupd (%rdx), %ymm0           # ymm0 = val[k], #B#val[k+3]
    vmulpd  %ymm1, %ymm0, %ymm0     # ymm0 = val * x[col]
    vaddpd  %ymm0, %ymm3, %ymm3     # accumulate (partial sums per lane)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec_loop

.Ltail:
    testq   %rcx, %rcx
    je      .Lstore

    # ---- scalar loop for the last <4 nonzeros ----
.Ltail_loop:
    movq    (%rax), %rsi            # column index
    vmovsd  (%rdx), %xmm0           # val[k]
    vmulsd  (%rbx,%rsi,8), %xmm0, %xmm0   # val[k] * x[col[k]]
    vaddsd  %xmm0, %xmm3, %xmm3     # accumulate in scalar sum
    addq    $8, %rax
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Ltail_loop

.Lstore:
    # ---- horizontal sum of the 4 partial sums in ymm3 ----
    vextractf128 $1, %ymm3, %xmm0   # xmm0 = | s2 | s3 |
    vaddpd   %xmm3, %xmm0, %xmm0    # xmm0 = | s0+s2 | s1+s3 |
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = | s1+s3 | ... |
    vaddsd   %xmm0, %xmm1, %xmm1    # total sum
    vmovsd   %xmm1, (%rbp)          # y[i] = result
    addq    $8, %rbp                # advance y
    jmp     .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size spmv, .-spmv
