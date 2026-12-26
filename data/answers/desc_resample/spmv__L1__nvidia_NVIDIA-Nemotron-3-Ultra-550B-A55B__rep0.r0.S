.text
.globl spmv
.type spmv, @function
.cfi_startproc
spmv:
    /* Load y (7th argument) before pushing callee-saved registers */
    movq    8(%rsp), %r11          # y

    /* Save callee-saved registers */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    /* Move arguments to callee-saved registers for the outer loop */
    movq    %rdi, %r10             # nrows
    movq    %rdx, %r12             # rowptr
    movq    %rcx, %r13             # col
    movq    %r8,  %r14             # val
    movq    %r9,  %r15             # x

    /* Create a mask of all ones for vgatherqpd */
    vpcmpeqd %ymm4, %ymm4, %ymm4   # ymm4 = all ones (mask)

    xorq    %rdi, %rdi             # i = 0

.row_loop:
    cmpq    %r10, %rdi
    jge     .done

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r12, %rdi, 8), %rax  # start = rowptr[i]
    movq    8(%r12, %rdi, 8), %rcx # end   = rowptr[i+1]
    cmpq    %rax, %rcx
    je      .zero_row

    /* Initialize accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    movq    %rax, %rsi             # k = start

.inner_loop:
    /* Check if at least 4 elements remain */
    leaq    -4(%rcx), %rdx
    cmpq    %rsi, %rdx
    jl      .remainder_loop

    /* Load 4 column indices (64-bit each) */
    vmovdqu (%r13, %rsi, 8), %ymm1
    /* Gather 4 x values: addresses = x + col[k]*8 */
    vgatherqpd (%r15, %ymm1, 8), %ymm4, %ymm2
    /* Load 4 values */
    vmovupd (%r14, %rsi, 8), %ymm3
    /* Multiply and accumulate */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rsi
    jmp     .inner_loop

.remainder_loop:
    cmpq    %rsi, %rcx
    jle     .horizontal_sum

    /* Scalar processing for 1-3 remaining elements */
    movq    (%r13, %rsi, 8), %rdx          # col[k]
    vmovsd  (%r15, %rdx, 8), %xmm1         # x[col[k]]
    vmovsd  (%r14, %rsi, 8), %xmm2         # val[k]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0            # accumulate into low element of ymm0
    incq    %rsi
    jmp     .remainder_loop

.horizontal_sum:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %rdi, 8)         # y[i] = sum
    jmp     .next_row

.zero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %rdi, 8)         # y[i] = 0

.next_row:
    incq    %rdi
    jmp     .row_loop

.done:
    /* Restore callee-saved registers */
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size spmv, .-spmv
