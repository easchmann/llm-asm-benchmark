.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load 7th argument (y) before modifying stack */
    movq    8(%rsp), %r10          # y = 7th argument

    /* Save callee‑saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments into preserved registers */
    movq    %rdi, %rbx             # rbx = nrows
    movq    %rdx, %r12             # r12 = rowptr
    movq    %rcx, %r13             # r13 = col
    movq    %r8,  %r14             # r14 = val
    movq    %r9,  %r15             # r15 = x
    xorq    %rdi, %rdi             # rdi = row index i = 0

    /* Prepare a constant all‑ones mask for gather (64‑bit lanes) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vcmpeqpd %ymm2, %ymm2, %ymm2   # ymm2 = 0xFFFF... (all ones)

outer_loop:
    cmpq    %rbx, %rdi             # i < nrows ?
    jge     done

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r12,%rdi,8), %rax    # rax = rowptr[i]
    movq    8(%r12,%rdi,8), %rdx   # rdx = rowptr[i+1]
    subq    %rax, %rdx             # rdx = row length (nnz)
    jz      zero_row               # empty row

    movq    %rdx, %r11             # r11 = nnz
    leaq    (%r13,%rax,8), %rsi    # rsi = &col[rowptr[i]]
    leaq    (%r14,%rax,8), %r8     # r8  = &val[rowptr[i]]

    /* Initialize accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1    # scalar accumulator = 0

    /* Vectorised inner loop (process 4 non‑zeros per iteration) */
    movq    %r11, %rcx
    andq    $-4, %rcx              # rcx = largest multiple of 4 <= nnz
    xorq    %r9, %r9               # j = 0
    testq   %rcx, %rcx
    jz      remainder_loop

vector_loop:
    vmovdqu (%rsi,%r9,8), %ymm1            # load 4 column indices (long[])
    vmovapd %ymm2, %ymm3                   # ymm3 = all‑ones mask
    vgatherqpd (%r15,%ymm1,8), %ymm1, %ymm3 # gather 4 x values (scale 8)
    vmulpd (%r8,%r9,8), %ymm3, %ymm3       # multiply by 4 matrix values
    vaddpd %ymm3, %ymm0, %ymm0             # accumulate in ymm0
    addq    $4, %r9
    cmpq    %rcx, %r9
    jl      vector_loop

    /* Horizontal reduction of ymm0 into xmm1 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

remainder_loop:
    cmpq    %r11, %r9
    jge     store_result

    movq    (%rsi,%r9,8), %rdx             # column index
    movsd   (%r15,%rdx,8), %xmm0           # x[col]
    mulsd   (%r8,%r9,8), %xmm0             # * val
    vaddsd  %xmm0, %xmm1, %xmm1            # scalar accumulate
    incq    %r9
    jmp     remainder_loop

store_result:
    movsd   %xmm1, (%r10,%rdi,8)           # y[i] = sum
    incq    %rdi
    jmp     outer_loop

zero_row:
    movq    $0, (%r10,%rdi,8)              # y[i] = 0.0
    incq    %rdi
    jmp     outer_loop

done:
    /* Restore callee‑saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
