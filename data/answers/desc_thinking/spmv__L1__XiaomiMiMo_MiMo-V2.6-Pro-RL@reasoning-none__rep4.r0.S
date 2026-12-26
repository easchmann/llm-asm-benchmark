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
    #   stack: y (double *)

    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # y = stack[rbp + 16]
    movq    16(%rbp), %r14
    # End pointer for rowptr: rowptr + nrows*8
    leaq    (%rdx, %rdi, 8), %r15
    # Initialize loop iterator i = 0
    xorq    %r12, %r12

.Lrow_loop:
    cmpq    %r15, %rdx
    je      .Lend_rows

    # k_start = rowptr[i]  (loaded via rdx as pointer)
    movq    (%rdx), %rax
    # k_end = rowptr[i+1]
    movq    8(%rdx), %r10

    cmpq    %r10, %rax
    je      .Lzero_row

    vpxor   %ymm0, %ymm0, %ymm0        # acc = 0.0

    # Check scalar functionality
    movq    %rax, %r11
    notq    %r11
    addq    %r10, %r11
    cmpq    $3, %r11
    jb      .Lscalar_loop

    # Vector Safe Zone: Get scalar alignment
    movq    %rax, %r11
    notq    %r11
    andq    $3, %r11                   # r11 = 3 - (k & 3)

    subq    %r11, %r10                 # Reduce k_end for safe vectorization

    # Scalar Lead-in
.Llead_in:
    testq   %r11, %r11
    jz      .Lvector_loop
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    decq    %r11
    jmp     .Llead_in

    # AVX2 Main Loop (4 elements at a time)
.Lvector_loop:
    cmpq    %r10, %rax
    jae     .Ltail_loop

    # Gather 4 x[col[k]] values
    vpcmpeqd %ymm3, %ymm3, %ymm3       # mask = all ones
    vpgatherqq %ymm3, (%r9, %ymm2, 8), %ymm1
    
    # Load val[k...k+3]
    vmovupd (%r8, %rax, 8), %ymm2
    
    # acc += val * x
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lvector_loop

    # Scalar Tail Loop
.Ltail_loop:
    cmpq    %r10, %rax
    jge     .Lreduce
    
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    incq    %rax
    jmp     .Ltail_loop

.Lreduce:
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r12, 8)
    jmp     .Lnext_row

.Lzero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r12, 8)

.Lnext_row:
    addq    $8, %rdx                   # rowptr++
    incq    %r12                       # i++
    jmp     .Lrow_loop

    # Scalar only inner loop (for rows with < 4 elements)
.Lscalar_loop:
    cmpq    %r10, %rax
    je      .Lscalar_reduce
    vmovsd  (%r8, %rax, 8), %xmm1
    movq    (%rcx, %rax, 8), %r13
    vmulsd  (%r9, %r13, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Lscalar_reduce:
    vmovsd  %xmm0, (%r14, %r12, 8)
    jmp     .Lnext_row

.Lend_rows:
    vzeroupper
    popq    %rbp
    ret
