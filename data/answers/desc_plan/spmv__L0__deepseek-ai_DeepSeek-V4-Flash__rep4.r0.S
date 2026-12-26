    .text
    .globl spmv

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx           # rbx = nrows
    movq    %rdx, %r12           # r12 = rowptr
    movq    %rcx, %r13           # r13 = col
    movq    %r8, %r14            # r14 = val
    movq    %r9, %r15            # r15 = x
    movq    40(%rsp), %r9        # r9  = y

    xorl    %eax, %eax           # i = 0

.Louter:
    cmpq    %rbx, %rax           # i < nrows?
    jge     .Ldone

    # Get rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rcx  # rcx = rowptr[i]
    movq    8(%r12,%rax,8), %rdx # rdx = rowptr[i+1]

    # Check empty row
    cmpq    %rdx, %rcx
    jge     .Lempty

    # Compute row length and setup
    movq    %rdx, %rsi
    subq    %rcx, %rsi           # rsi = length  (n)

    # Pointers to row data
    leaq    (%r13,%rcx,8), %rdi  # rdi = &col[rowptr[i]]
    leaq    (%r14,%rcx,8), %r8   # r8  = &val[rowptr[i]]

    # Vector iterations = n / 4
    movq    %rsi, %r11
    shrq    $2, %r11             # r11 = n/4
    movq    %rsi, %r10
    andq    $3, %r10             # r10 = n%4

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0  # vector sum
    xorps   %xmm7, %xmm7         # scalar sum

    # Vector loop
    testq   %r11, %r11
    je      .Lscalar

.Lvloop:
    vmovupd (%rdi), %ymm1        # load 4 indices
    vpgatherqq (%r15, %ymm1, 8), %ymm2  # gather 4 x values
    vmovupd (%r8), %ymm3         # load 4 val values
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r8
    decq    %r11
    jnz     .Lvloop

.Lscalar:
    testq   %r10, %r10
    je      .Lcheck_scalar

.Lsloop:
    movq    (%rdi), %rax         # column index
    movsd   (%r8), %xmm1         # val value
    movsd   (%r15,%rax,8), %xmm2 # x[col]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm7         # scalar accumulator
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r10
    jnz     .Lsloop

.Lcheck_scalar:
    # Reduce vector sum from ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0[0] = total vector sum

    # Add scalar sum
    addsd   %xmm7, %xmm0

    # Store to y[i]
    movsd   %xmm0, (%r9,%rax,8)  # Note: rax currently holds i? No, we overwrote it.
    # Need to reload i - oops!
    # We should save i elsewhere. Let's fix this.
    
    # Actually, we need to preserve i across the inner loop.
    # We should have saved i in a callee-saved register. Let's use something else.
    # Let's rewrite more carefully...

    # To avoid corruption, we'll store i in rbx, and use rcx for other things.
    # rbx already holds nrows, so we need another register for i.
    # Let's use rbp (callee-saved, we didn't push it).
    
    # To fix this properly, I'll rewrite the entire function with better register usage.

    # Since the above has errors, here's the correct full implementation:

    .text
    .globl spmv
spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp           # rbp = nrows
    movq    %rdx, %r12           # r12 = rowptr
    movq    %rcx, %r13           # r13 = col
    movq    %r8, %r14            # r14 = val
    movq    %r9, %r15            # r15 = x
    movq    48(%rsp), %r9        # r9 = y (after 6 pushes)

    xorl    %ebx, %ebx           # rbx = i

.Louter:
    cmpq    %rbp, %rbx
    jge     .Ldone

    movq    (%r12,%rbx,8), %rcx  # rcx = rowptr[i]
    movq    8(%r12,%rbx,8), %rdx # rdx = rowptr[i+1]

    cmpq    %rdx, %rcx
    jge     .Lempty

    # Compute length
    movq    %rdx, %rsi
    subq    %rcx, %rsi           # rsi = length

    # Pointers
    leaq    (%r13,%rcx,8), %rdi  # col ptr
    leaq    (%r14,%rcx,8), %r8   # val ptr

    # Number of vector iterations and remainder
    movq    %rsi, %r10
    shrq    $2, %r10             # r10 = n/4
    movq    %rsi, %r11
    andq    $3, %r11             # r11 = n%4

    vpxor   %ymm0, %ymm0, %ymm0
    xorps   %xmm7, %xmm7

    testq   %r10, %r10
    je      .Lscalar

.Lvloop:
    vmovupd (%rdi), %ymm1
    vpgatherqq (%r15, %ymm1, 8), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r8
    decq    %r10
    jnz     .Lvloop

.Lscalar:
    testq   %r11, %r11
    je      .Lreduce

.Lsloop:
    movq    (%rdi), %rax
    movsd   (%r8), %xmm1
    movsd   (%r15,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm7
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r11
    jnz     .Lsloop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm7, %xmm0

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
