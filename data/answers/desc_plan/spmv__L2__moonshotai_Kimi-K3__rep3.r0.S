# spmv: y = M x, with M in CSR format.
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     y is 7th argument on the stack.
#
# Register use:
#   r10 = y,        r11 = row index i
#   rax = byte offset of j (8*j), rsi = byte offset of end (8*end)
#   rbx = vector-loop limit (endd-32), then col[j] in the scalar tail
#   ymm0 = accumulator, ymm1 = gathered x / product, ymm2 = val vector,
#   ymm3 = col indices, ymm4 = gather mask

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx                    # y moves from 8(%rsp) to 16(%rsp)
    movq    16(%rsp), %r10          # r10 = y
    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    movq    (%rdx,%r11,8), %rax     # start = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end   = rowptr[i+1]
    shlq    $3, %rax                # convert to byte offsets
    shlq    $3, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    leaq    -32(%rsi), %rbx         # limit = endd - 32 (may be negative)
    cmpq    %rbx, %rax
    jg      .Lreduce                # fewer than 4 elements: skip vector loop

.Lvec:                              # while (rax <= limit): 4 nonzeros/iter
    vmovdqu (%rcx,%rax), %ymm3      # col[j..j+3] (64-bit indices)
    vpcmpeqd %ymm4, %ymm4, %ymm4    # all-ones mask (gather consumes it)
    vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm1   # x[col[j..j+3]]
    vmovupd (%r8,%rax), %ymm2       # val[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    cmpq    %rbx, %rax
    jle     .Lvec

.Lreduce:                           # horizontal sum of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:                             # while (rax < rsi): 0..3 scalar steps
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax), %rbx       # col[j]
    vmovsd  (%r8,%rax), %xmm1       # val[j]
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = row dot product
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
