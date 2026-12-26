    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Since n is in rdi, we'll keep it in rbp, and copy others
    movq    %rdi, %rbp        # rbp = n
    movq    %rsi, %r12        # r12 = L
    movq    %rdx, %r13        # r13 = x
    movq    %rcx, %r14        # r14 = y

    # Handle special small n case: if n < 8, use scalar code
    cmpq    $8, %rbp
    jl      .Lscalar

    # Vectorized main loop over rows i = 0 .. n-1
    xorq    %r15, %r15        # i = 0
.Lrow_loop:
    movq    %r15, %rax        # i
    imulq   %rbp, %rax        # i*n (byte offset scale since each double is 8 bytes)
    shlq    $3, %rax
    addq    %r12, %rax        # row pointer = L + i*n

    # Zero out accumulator ymm0 for this row
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1   # will hold partial sums for upper part if needed

    # Loop over columns j = 0 .. i (inclusive), vectorized 4 at a time
    xorq    %rbx, %rbx        # j = 0
    movq    %rbp, %rax        # will reuse

.Lcol_loop:
    movq    %rbx, %rcx
    addq    $4, %rcx
    cmpq    %rcx, %r15        # if j+4 <= i, we can do 4 at a time
    jge     .Lcol_4

    # Scalar tail for remaining columns (0 to maybe 3)
.Lcol_scalar_tail:
    cmpq    %rbx, %r15
    jl      .Ldone_cols
    # scalar multiply: ymm0 += L[i*n + j] * x[j]
    movsd   (%rax,%rbx,8), %xmm2
    mulsd   (%r13,%rbx,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rbx
    jmp     .Lcol_scalar_tail

.Lcol_4:
    # Perform 4 multiplications and add to ymm0
    vmovupd (%rax,%rbx,8), %ymm2        # L[i*n + j .. j+3]
    vmovupd (%r13,%rbx,8), %ymm3        # x[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     .Lcol_loop

.Ldone_cols:
    # Horizontal sum of ymm0 into a single double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result to y[i]
    movsd   %xmm0, (%r14,%r15,8)

    # Next row
    incq    %r15
    cmpq    %rbp, %r15
    jl      .Lrow_loop
    jmp     .Ldone

# -------- Scalar implementation for generic small n (n<8) --------
.Lscalar:
    xorq    %r15, %r15        # i = 0
.Lscalar_row:
    xorq    %rbx, %rbx        # j = 0
    xorpd   %xmm0, %xmm0
.Lscalar_inner:
    cmpq    %r15, %rbx
    jg      .Lscalar_store
    # acc += L[i*n+j] * x[j]
    movq    %r15, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %rdx
    addq    %r12, %rdx
    movsd   (%rdx,%rbx,8), %xmm1
    mulsd   (%r13,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    jmp     .Lscalar_inner

.Lscalar_store:
    movsd   %xmm0, (%r14,%r15,8)
    incq    %r15
    cmpq    %rbp, %r15
    jl      .Lscalar_row

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
