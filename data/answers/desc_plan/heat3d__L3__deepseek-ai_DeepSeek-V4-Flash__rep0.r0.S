    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.Lconst_0125:
    .double 0.125, 0.125, 0.125, 0.125

    .text
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save original args
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Check AVX support (simple CPUID)
    movl    $1, %eax
    cpuid
    andl    $0x18000000, %ecx   # check OSXSAVE and AVX bits
    cmpl    $0x18000000, %ecx
    je      .Luse_avx
    # Fallback to SSE2 path (just call scalar)

.Luse_avx:
    # Register allocation for loops:
    # r13 = n, r12 = tsteps, r14 = A, r15 = B
    # r8 = n-2, r9 = n*n, r10 = n*n*8
    movq    %r13, %r8
    subq    $2, %r8
    movq    %r13, %r9
    imulq   %r13, %r9           # n*n
    movq    %r9, %r10
    shlq    $3, %r10            # n*n*8

    # outer tsteps loop
    xorl    %ebx, %ebx
.Ltstep:
    cmpq    %r12, %rbx
    jae     .Ldone

    # A -> B pass
    # setup i loop: i = 1 to n-2
    movq    $1, %rbp
.Li_loop_A:
    cmpq    %r8, %rbp
    ja      .Lend_i_loop_A
    addq    $1, %rbp            # adjust to check >= n-1?  Actually loop while i <= n-2

    # Actually redo: simpler to use separate counter
    # We'll use rbx for i, but rbx is tstep loop counter now. Use another reg.
    # Use r11 for i.

    # We'll write a slower but clear nested loop with regs carefully.
    # Use r10 as n*n*8, r9 as n*n

    # For each i, set j loop
    # Recompute pointers from base

    # We'll just implement simple triple loop with recomputing addresses each iteration.
    # i from 1 to n-2
    movq    $1, %r12            # i = 1
.Li_loop:
    cmpq    %r8, %r12
    ja      .Ldone_i

    # j from 1 to n-2
    movq    $1, %r13            # j = 1
.Lj_loop:
    cmpq    %r8, %r13
    ja      .Ldone_j

    # k from 1 to n-2
    movq    $1, %r11            # k = 1
.Lk_loop:
    cmpq    %r8, %r11
    ja      .Ldone_k

    # compute addresses
    # idx = ((i*n + j)*n + k)*8
    movq    %r12, %rax
    imulq   %r9, %rax           # i*n*n
    movq    %r13, %rcx
    imulq   %r13, %rcx          # j*n
    addq    %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax            # *8

    # source (A) and dest (B) – but we might have swapped roles
    leaq    (%r14,%rax), %rsi   # A[i,j,k]
    leaq    (%r15,%rax), %rdi   # B[i,j,k]

    # neighbors
    # i-1 and i+1: offset ± n*n*8
    leaq    (%r14,%rax), %rdx
    subq    %r10, %rdx          # A[i-1,j,k]
    leaq    (%r14,%rax), %r8
    addq    %r10, %r8           # A[i+1,j,k]

    # j-1 and j+1: offset ± n*8
    movq    %r13, %rcx
    imulq   %r13, %rcx          # j*n
    shlq    $3, %rcx            # (j*n)*8
    leaq    (%r14,%rax), %r9
    subq    %rcx, %r9           # A[i,j-1,k]
    leaq    (%r14,%rax), %r10
    addq    %rcx, %r10          # A[i,j+1,k]

    # k-1 and k+1: offset ± 8
    leaq    (%r14,%rax), %r11
    subq    $8, %r11            # A[i,j,k-1]
    leaq    (%r14,%rax), %r12
    addq    $8, %r12            # A[i,j,k+1]

    # scalar computation (no vectorization for simplicity)
    movsd   (%rdx), %xmm0
    addsd   (%r8), %xmm0
    addsd   (%r9), %xmm0
    addsd   (%r10), %xmm0
    addsd   (%r11), %xmm0
    addsd   (%r12), %xmm0
    movsd   (%rsi), %xmm1
    mulsd   .Lconst_0125(%rip), %xmm0
    subsd   %xmm1, %xmm0        # sum_neighbors - center (will multiply by 0.125 later)
    # Actually: B = A + 0.125*(sum_neighbors - 6*A)
    movsd   %xmm1, %xmm2
    mulsd   $6, %xmm2           # 6*A
    subsd   %xmm2, %xmm0        # sum_neighbors - 6*A
    mulsd   .Lconst_0125(%rip), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    # increment k
    incq    %r11
    jmp     .Lk_loop
.Ldone_k:
    # increment j
    incq    %r13
    jmp     .Lj_loop
.Ldone_j:
    # increment i
    incq    %r12
    jmp     .Li_loop
.Ldone_i:

    # B -> A pass (same code with A and B swapped)
    # Swap A and B pointers
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    # loops identical, just pointers swapped
    movq    $1, %r12
.Li_loop2:
    cmpq    %r8, %r12
    ja      .Ldone_i2
    movq    $1, %r13
.Lj_loop2:
    cmpq    %r8, %r13
    ja      .Ldone_j2
    movq    $1, %r11
.Lk_loop2:
    cmpq    %r8, %r11
    ja      .Ldone_k2

    movq    %r12, %rax
    imulq   %r9, %rax
    movq    %r13, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax

    leaq    (%r14,%rax), %rsi   # source (now B)
    leaq    (%r15,%rax), %rdi   # dest (now A)

    # neighbors (using same offset logic)
    leaq    (%r14,%rax), %rdx
    subq    %r10, %rdx
    leaq    (%r14,%rax), %r8
    addq    %r10, %r8

    movq    %r13, %rcx
    imulq   %r13, %rcx
    shlq    $3, %rcx
    leaq    (%r14,%rax), %r9
    subq    %rcx, %r9
    leaq    (%r14,%rax), %r10
    addq    %rcx, %r10

    leaq    (%r14,%rax), %r11
    subq    $8, %r11
    leaq    (%r14,%rax), %r12
    addq    $8, %r12

    movsd   (%rdx), %xmm0
    addsd   (%r8), %xmm0
    addsd   (%r9), %xmm0
    addsd   (%r10), %xmm0
    addsd   (%r11), %xmm0
    addsd   (%r12), %xmm0
    movsd   (%rsi), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   $6, %xmm2
    subsd   %xmm2, %xmm0
    mulsd   .Lconst_0125(%rip), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    incq    %r11
    jmp     .Lk_loop2
.Ldone_k2:
    incq    %r13
    jmp     .Lj_loop2
.Ldone_j2:
    incq    %r12
    jmp     .Li_loop2
.Ldone_i2:

    # Swap back for next iteration? Actually we swapped; for next tstep we need original A/B.
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    incq    %rbx
    jmp     .Ltstep

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
