    .text
    .globl spmv

spmv:
    # Preserve callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbp           # rbp = nrows
    movq    %rdx, %r12           # r12 = rowptr
    movq    %rcx, %r13           # r13 = col
    movq    %r8,  %r14           # r14 = val
    movq    %r9,  %r15           # r15 = x
    movq    48(%rsp), %r9        # r9  = y  (after 6 pushes)

    xorl    %ebx, %ebx           # rbx = i (outer loop index)

.Louter:
    cmpq    %rbp, %rbx
    jge     .Ldone

    # Load row boundaries
    movq    (%r12,%rbx,8), %rcx  # rcx = rowptr[i]
    movq    8(%r12,%rbx,8), %rdx # rdx = rowptr[i+1]

    # Check for empty row
    cmpq    %rdx, %rcx
    jge     .Lempty

    # Row length = rdx - rcx
    movq    %rdx, %rsi
    subq    %rcx, %rsi           # rsi = length

    # Pointers to first element of this row
    leaq    (%r13,%rcx,8), %rdi  # rdi = &col[rowptr[i]]
    leaq    (%r14,%rcx,8), %r8   # r8  = &val[rowptr[i]]

    # Vector iterations = length / 4, remainder = length % 4
    movq    %rsi, %r10
    shrq    $2, %r10             # r10 = n/4
    movq    %rsi, %r11
    andq    $3, %r11             # r11 = n%4

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0  # vector sum = 0
    xorps   %xmm7, %xmm7         # scalar sum = 0

    # Process vector chunks of 4
    testq   %r10, %r10
    je      .Lscalar

.Lvloop:
    vmovupd (%rdi), %ymm1            # load 4 column indices
    # Set up mask: all 1s in ymm2 (then use ymm2 as both mask and destination)
    vpcmpeqd %ymm2, %ymm2, %ymm2    # ymm2 = all ones (mask)
    vpgatherqq 0(%r15,%ymm1,8), %ymm2   # gather 4 x values into ymm2
    vmovupd (%r8), %ymm3             # load 4 val values
    vmulpd  %ymm3, %ymm2, %ymm2      # multiply x * val
    vaddpd  %ymm2, %ymm0, %ymm0      # accumulate
    addq    $32, %rdi                # advance col pointer by 4*8
    addq    $32, %r8                 # advance val pointer by 4*8
    decq    %r10
    jnz     .Lvloop

.Lscalar:
    # Scalar remainder (0 to 3 elements)
    testq   %r11, %r11
    je      .Lreduce

.Lsloop:
    movq    (%rdi), %rax              # column index
    movsd   (%r8), %xmm1              # val value
    movsd   (%r15,%rax,8), %xmm2      # x[col]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm7              # scalar accumulator
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r11
    jnz     .Lsloop

.Lreduce:
    # Horizontal sum of the 4-vector
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # total in xmm0[0]

    # Add scalar remainder
    addsd   %xmm7, %xmm0

    # Store result to y[i]
    movsd   %xmm0, (%r9,%rbx,8)

    incq    %rbx
    jmp     .Louter

.Lempty:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
