# spmv -- sparse matrix (CSR) times dense vector, x86-64 GNU assembly (AT&T syntax)
# System V ABI: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp at entry)=y
# Vectorized inner loop: 4 nonzeros per iteration with AVX (256-bit).
# The per-row lane accumulator is stored to a stack scratch buffer and the four
# lane sums are added as plain scalars, which is robust regardless of lane order
# (each lane pairs val[k+j] with x[col[k+j]] correctly; the horizontal order is
# irrelevant for a plain sum).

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
    subq    $32, %rsp           # 32-byte scratch buffer for the 4 lane sums
                        # entry rsp+8 = y -> now at 88(%rsp)

    movq    %rdx, %rbx          # rbx = rowptr (advances one entry per row)
    movq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%rdx,%rax), %rbp   # rbp = rowptr + 8*nrows (end marker)
    movq    %rcx, %r13          # r13 = col (fixed base)
    movq    %r8,  %r14          # r14 = val (base)
    movq    %r9,  %r15          # r15 = x (base)
    movq    88(%rsp), %r12      # r12 = y (advances one element per row)

.Lrow_loop:
    cmpq    %rbp, %rbx
    je      .Ldone

    movq    (%rbx), %rsi        # rsi = rowptr[i]   (start index)
    movq    8(%rbx), %rdx       # rdx = rowptr[i+1] (end index)
    addq    $8, %rbx
    subq    %rsi, %rdx          # rdx = number of nonzeros in this row
    leaq    (%r13,%rsi,8), %rax # rax = col + start
    leaq    (%r14,%rsi,8), %rcx # rcx = val + start
    vxorpd  %xmm3, %xmm3, %xmm3 # acc = 0 (VEX.128 zeroes upper -> ymm3 = 0)

    cmpq    $4, %rdx
    jb      .Ltail

    # ---- main vector loop: 4 nonzeros per iteration ----
.Lvec_loop:
    movq    (%rax), %r8         # col[k+0]
    movq    8(%rax), %r9        # col[k+1]
    movq    16(%rax), %r10      # col[k+2]
    movq    24(%rax), %r11      # col[k+3]
    vmovsd  (%r15,%r8,8), %xmm1     # xmm1 = x[col[k+0]]
    vmovhpd (%r15,%r9,8), %xmm1, %xmm1   # high half = x[col[k+1]]
    vmovsd  (%r15,%r10,8), %xmm2    # xmm2 = x[col[k+2]]
    vmovhpd (%r15,%r11,8), %xmm2, %xmm2  # high half = x[col[k+3]]
    vinsertf128 $1, %xmm2, %ymm1, %ymm1  # ymm1 = x[c0], x[c1], x[c2], x[c3]
    vmovupd (%rcx), %ymm0           # ymm0 = val[k..k+3]
    vmulpd  %ymm1, %ymm0, %ymm0     # val * x[c]
    vaddpd  %ymm0, %ymm3, %ymm3     # accumulate per-lane partial sums
    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lvec_loop

.Ltail:
    testq   %rdx, %rdx
    je      .Lstore

    # ---- scalar loop for the last <4 nonzeros ----
.Ltail_loop:
    movq    (%rax), %rsi            # column index
    vmovsd  (%rcx), %xmm0           # val[k]
    vmulsd  (%r15,%rsi,8), %xmm0, %xmm0   # val[k] * x[col[k]]
    vaddsd  %xmm0, %xmm3, %xmm3     # accumulate
    addq    $8, %rax
    addq    $8, %rcx
    subq    $1, %rdx
    jne     .Ltail_loop

.Lstore:
    # ---- total = sum of the four lane partial sums ----
    vmovupd %ymm3, (%rsp)           # spill 4 partial sums to stack
    vmovsd  (%rsp), %xmm0
    vaddsd  8(%rsp), %xmm0, %xmm0
    vaddsd  16(%rsp), %xmm0, %xmm0
    vaddsd  24(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12)           # y[i] = result
    addq    $8, %r12
    jmp     .Lrow_loop

.Ldone:
    addq    $32, %rsp
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size   spmv, .-spmv
