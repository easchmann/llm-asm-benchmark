    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments:
    #   rdi: nrows
    #   rsi: ncols
    #   rdx: rowptr (const long *)
    #   rcx: col (const long *)
    #   r8: val (const double *)
    #   r9: x (const double *)
    #   [rsp+8]: y (double *), after call pushes return addr

    # Push callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Still 16-byte aligned after 5 pushes? Let's check: at spmv entry, rsp%16==8
    # pushq -> 0*... let's just rely on vmovups (unaligned), safe here.
    # But to be safe with alignment for any potential aligned moves, we use unaligned ops.

    # y = argument 7; we pushed 5 times, base rbp gives access
    movq    16(%rbp), %r11   # y pointer (7th arg)

    # Update rowptr end
    leaq    (%rdx, %rdi, 8), %r15   # rowptr_end
    xorq    %r12, %r12              # i = 0

.Lrow_loop:
    cmpq    %r15, %rdx
    je      .Lend_rows

    movq    (%rdx), %rax        # k_start = rowptr[i]
    movq    8(%rdx), %r10       # k_end   = rowptr[i+1]

    cmpq    %r10, %rax
    je      .Lzero_row

    # Initialize accumulator (scalar starting point)
    vxorpd  %xmm0, %xmm0, %xmm0   # acc = 0.0

    # Check count:
    movq    %r10, %r14
    subq    %rax, %r14              # count = k_end - k_start

    cmpq    $4, %r14
    jb      .Lscalar_only

    # Need cleanup to 4-aligned in k index:
    movq    %rax, %r14
    andq    $3, %r14              # offset = k_start & 3
    jz      .Laligned_vec

.Llead_in:
    # How many scalar steps to reach alignment
    movq    %rax, %r13
    andq    $3, %r13
    movq    $4, %r14
    subq    %r13, %r14              # lead-in count = 4 - (k&3)
    cmpq    %r10, %rax
    jae     .Ltail_after_lead
.Llead_loop:
    cmpq    %r10, %rax
    jae     .Ltail_after_lead
    # process one elem
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    decq    %r14
    testq   %r14, %r14
    jnz     .Llead_loop
    # after lead in, rax should be aligned (rax%4==0) OR count exhausted

.Laligned_vec:
    # Vector loop using 4 lanes, requires rax track starting at aligned position
    # But actually ymm gathers don't need indexing alignment -- but we use same to
    # simplify. Since column arrays need gather we use vpgatherqq on ymm indices.

    # Determine how many x4 packed groups fit: k_count divisible by 4 starting at rax
    movq    %r10, %r14
    subq    %rax, %r14              # remaining count
    shrq    $2, %r14
    testq   %r14, %r14
    jz      .Ltail_after_lead       # could happen when remainder < 4

    # Loop vectorized over 4
.Lvec_loop:
    testq   %r14, %r14
    jz      .Ltail_after_lead

    # Load 4 column indices
    vmovdqu (%rcx, %rax, 8), %ymm2   # 4 columns (longs)

    # Gather 4 x[col] using ymm2 as index, mask = all ones
    vpcmpeqd    %ymm3, %ymm3, %ymm3   # mask all ones (set by bytes)
    vpgatherqq  %ymm3, (%r9, %ymm2, 8), %ymm1   # ymm1 = x[col...]

    # Load 4 vals
    vmovupd (%r8, %rax, 8), %ymm4

    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    decq    %r14
    jmp     .Lvec_loop

.Ltail_after_lead:
    cmpq    %r10, %rax
    jge     .Lreduce
.Ltail_loop:
    cmpq    %r10, %rax
    jge     .Lreduce
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail_loop

.Lscalar_only:
.Lscalar_loop:
    cmpq    %r10, %rax
    jge     .Lreduce
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    # xmmm 0 = partly zero (upper xmm uninit -- fix first zero everything once)
    # Note: ymm0 lower 128 may hold accumulator. Extract to xmm then reduce ways.
    # Problem: ymm0 upper half is garbage if we started with vxorpd xmm. Let's
    # compute carefully using full ymm zero at start of loop.
    # To avoid complexity, we'll just fold lower 128 since we keep acc in xmm0
    # For vector portion we accumulated into ymm0. Need to also carry xmm0's low
    # Add upper 128 of ymm0 into low 128 for safety
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # now xmm0[0] = total
    vmovsd  %xmm0, (%r11, %r12, 8)
    addq    $8, %rdx
    incq    %r12
    jmp     .Lrow_loop

.Lzero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %r12, 8)
    addq    $8, %rdx
    incq    %r12
    jmp     .Lrow_loop

.Lend_rows:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    movq    %rbp, %rsp
    popq    %rbp
    ret
