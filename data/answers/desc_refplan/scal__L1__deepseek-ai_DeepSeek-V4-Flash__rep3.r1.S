    .text
    .globl scal
    .type scal, @function

scal:
    # System V: n in rdi, x in rsi, a in xmm0
    # Broadcast a to all four lanes of ymm0
    vbroadcastsd  %xmm0, %ymm0

    # Compute n & -4 for the vector loop bound
    movq    %rdi, %rax
    andq    $-4, %rax

    # Vector loop index i in rcx
    xorl    %ecx, %ecx

    # Check if we have at least 4 elements
    cmpq    %rax, %rcx
    jae     scalar_loop

vector_loop:
    # Load x[i..i+3] (4 doubles)
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      vector_loop

scalar_loop:
    # Tail: handle remaining elements (0 to 3)
    cmpq    %rdi, %rcx
    jae     done

scalar_step:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      scalar_step

done:
    vzeroupper
    ret
    .size scal, .-scal
