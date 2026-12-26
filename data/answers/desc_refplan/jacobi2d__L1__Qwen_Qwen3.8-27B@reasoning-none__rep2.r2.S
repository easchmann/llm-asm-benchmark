# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# 0.2 as double in 64-bit
    .section .rodata
    .align 8
Lconst_02:
    .double 0.2
    .section .text

jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Load 0.2 and broadcast to ymm15
    vmovsd  Lconst_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Total half-steps = 2 * tsteps
    movq    %rdi, %r8
    addq    %rdi, %r8              # r8 = 2 * tsteps

    # stride = 8 * n bytes
    movq    %rsi, %rax
    salq    $3, %rax               # rax = 8 * n

    # Outer loop over half-steps
Louter:
    testq   %r8, %r8
    jle     Ldone

    # Initialize row pointers for i = 1
    # rbx  = source row 0  = rdx + 0
    movq    %rdx, %rbx
    # r12  = source row 1  = rdx + stride
    leaq    (%rdx,%rax), %r12
    # r13  = source row 2  = rdx + 2*stride
    leaq    (%r12,%rax), %r13
    # r14  = dest row 1    = rcx + stride
    leaq    (%rcx,%rax), %r14

    # r10 = current row index i
    movq    $1, %r10

    # Last interior row index = n - 2
    leaq    -2(%rsi), %r11         # r11 = n - 2

    # Inner loop over rows
Linner:
    cmpq    %r10, %r11
    jg      Lnext_step

    # Compute vector loop end column
    # Number of interior columns = n - 2
    # Vector processes 4 at a time starting from column 1
    # Vector loop runs while j <= n - 5 (i.e., j + 3 <= n - 2)
    # So vec_end = 1 + ((n-2) & ~3), which is the first column NOT processed by vector
    # We need: vec_end = 1 + ((n - 2) & -4)

    movq    %rsi, %r9
    leaq    -2(%r9), %r9           # r9 = n - 2
    andq    $-4, %r9               # r9 = (n-2) & -4
    leaq    1(%r9), %r9            # r9 = 1 + ((n-2) & -4) = first col after vector part

    # Current column
    movq    $1, %r15               # r15 = j, start at 1

    # Vector loop: process 4 columns at a time
Lvec_loop:
    cmpq    %r15, %r9
    jge     Lscalar_loop

    # Load 5 vectors of 4 doubles each
    # A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]

    # ymm0 = A[i][j]
    vmovupd (%r12,%r15,8), %ymm0
    # ymm1 = A[i][j-1]
    vmovupd -8(%r12,%r15,8), %ymm1
    # ymm2 = A[i][j+1]
    vmovupd 8(%r12,%r15,8), %ymm2

    # ymm0 += ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # ymm0 += ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # ymm0 += A[i+1][j]
    vaddpd  (%r13,%r15,8), %ymm0, %ymm0
    # ymm0 += A[i-1][j]
    vaddpd  (%rbx,%r15,8), %ymm0, %ymm0
    # ymm0 *= 0.2
    vmulpd  %ymm15, %ymm0, %ymm0
    # Store to dest row
    vmovupd %ymm0, (%r14,%r15,8)

    # Advance by 4 columns
    addq    $4, %r15
    jmp     Lvec_loop

    # Scalar loop for remaining columns
Lscalar_loop:
    # r11 = n - 2
Lscalar_inner:
    cmpq    %r15, %r11
    jg      Ladvance_row

    # Load 5 scalars
    # A[i][j]
    vmovsd  (%r12,%r15,8), %xmm0
    # A[i][j-1]
    vmovsd  -8(%r12,%r15,8), %xmm1
    # A[i][j+1]
    vmovsd  8(%r12,%r15,8), %xmm2
    # A[i+1][j]
    vmovsd  (%r13,%r15,8), %xmm3
    # A[i-1][j]
    vmovsd  (%rbx,%r15,8), %xmm4

    # Sum them up
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    # Multiply by 0.2
    vmulsd  %xmm15, %xmm0, %xmm0
    # Store
    vmovsd  %xmm0, (%r14,%r15,8)

    addq    $1, %r15
    jmp     Lscalar_inner

    # Advance to next row
Ladvance_row:
    addq    %rax, %rbx
    addq    %rax, %r12
    addq    %rax, %r13
    addq    %rax, %r14
    addq    $1, %r10
    jmp     Linner

    # Next half-step: swap source and destination
Lnext_step:
    xchgq   %rdx, %rcx
    decq    %r8
    jmp     Louter

Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
