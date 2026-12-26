    .file   "jacobi2d.s"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 8
Ldc_0p2:
    .double 0.2

    .section .text
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Save arguments
    movq    %rsi, %rbx        # rbx = n
    shlq    $1, %rdi          # rdi = 2 * tsteps (half-steps remaining)

    # Broadcast 0.2 into ymm15
    vbroadcastsd Ldc_0p2(%rip), %ymm15

    # Precompute row stride (8*n bytes) in r12
    movq    %rbx, %r12
    shlq    $3, %r12          # r12 = 8 * n

    # Compute n - 2 (interior elements per row)
    movq    %rbx, %rax
    subq    $2, %rax          # rax = n - 2

    # vector_end = 1 + ((n-2) & -4)
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11        # r11 = vector_end

    # r9 = n - 2 (end of interior columns, exclusive)
    movq    %r11, %r9
    movq    %rbx, %r9
    subq    $2, %r9

Lhalf_loop:
    testq   %rdi, %rdi
    jle     Ldone

    # rdx = src base, rcx = dst base
    # Iterate i from 1 to n-2 (inclusive), total n-2 iterations

    # r10 = remaining row count (n - 2)
    movq    %r9, %r10
    testq   %r10, %r10
    jle     Lswap_and_next

    # Initialize row pointers for i = 1
    # Source: row i (middle), row i-1 (top), row i+1 (bottom)
    # Destination: row i

    leaq    (%rdx, %r12, 1), %r13   # r13 = src row 1 (middle)
    movq    %rdx, %r14               # r14 = src row 0 (top)
    leaq    (%rdx, %r12, 2), %r15   # r15 = src row 2 (bottom)
    leaq    (%rcx, %r12, 1), %r8    # r8 = dst row 1

Lrow_loop:
    # Vector part: j from 1 while j < vector_end (r11), step 4
    movq    $1, %rax

Lvec_loop:
    cmpq    %r11, %rax
    jge     Lscalar_part

    # Load centre, left, right, bottom, top
    vmovupd (%r13, %rax, 8), %ymm0
    vmovupd -8(%r13, %rax, 8), %ymm1
    vmovupd 8(%r13, %rax, 8), %ymm2
    vmovupd (%r15, %rax, 8), %ymm3
    vmovupd (%r14, %rax, 8), %ymm4

    # Sum: centre + left + right + bottom + top
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store
    vmovupd %ymm0, (%r8, %rax, 8)

    addq    $4, %rax
    jmp     Lvec_loop

Lscalar_part:
    # Scalar part: j from vector_end to n-2, inclusive
    movq    %r11, %rax

Lscalar_loop:
    cmpq    %r9, %rax
    jge     Lend_row

    # Load and compute scalar
    movsd   (%r13, %rax, 8), %xmm0
    addsd   -8(%r13, %rax, 8), %xmm0
    addsd   8(%r13, %rax, 8), %xmm0
    addsd   (%r15, %rax, 8), %xmm0
    addsd   (%r14, %rax, 8), %xmm0
    mulsd   Ldc_0p2(%rip), %xmm0
    movsd   %xmm0, (%r8, %rax, 8)

    addq    $1, %rax
    jmp     Lscalar_loop

Lend_row:
    # Advance row pointers by one row (8*n bytes)
    addq    %r12, %r13
    addq    %r12, %r14
    addq    %r12, %r15
    addq    %r12, %r8

    decq    %r10
    jg      Lrow_loop

Lswap_and_next:
    # Swap src and dst for next half-step
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     Lhalf_loop

Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
