    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Entry (System V x86-64):
    #   %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col
    #   %r8 = val, %r9 = x, 8(%rsp) = y

    movq  8(%rsp), %r11         # y
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdx, %r12            # rowptr
    movq  %rcx, %r13            # col
    movq  %r8,  %r14            # val
    movq  %r9,  %r15            # x
    # %rdi = nrows, %r11 = y

    xorq  %rcx, %rcx            # i = 0
.Louter:
    cmpq  %rcx, %rdi
    jge   .Ldone

    movq  (%r12, %rcx, 8), %rax     # start = rowptr[i]
    movq  8(%r12, %rcx, 8), %rdx    # end   = rowptr[i+1]

    # --- Vector portion (4 doubles per iteration) ---
    movq  %rdx, %r8
    subq  %rax, %r8                 # r8 = end - start
    shrq  $2, %r8                   # r8 = (end - start) / 4
    movq  %rax, %r9                 # k = start
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator = 0

.Lvec_loop:
    testq %r8, %r8
    jz    .Lscalar
    decq  %r8
    vmovdqu   (%r13, %r9, 8), %ymm1     # col[k .. k+3]
    vgatherqpd (%r15), %ymm1, %ymm2     # x[col[k .. k+3]]
    vmovupd   (%r14, %r9, 8), %ymm3     # val[k .. k+3]
    vmulpd    %ymm2, %ymm3, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    addq  $4, %r9
    jmp   .Lvec_loop

    # --- Scalar tail ---
.Lscalar:
    cmpq  %r9, %rdx
    jge   .Lstore
    movq  (%r13, %r9, 8), %r8           # col[k]
    movsd (%r14, %r9, 8), %xmm1         # val[k]
    movsd (%r15, %r8, 8), %xmm2         # x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq  $1, %r9
    jmp   .Lscalar

    # --- Store y[i] ---
.Lstore:
    movq  %xmm0, (%r11, %rcx, 8)
    addq  $1, %rcx
    jmp   .Louter

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret
    .size spmv, .-spmv
