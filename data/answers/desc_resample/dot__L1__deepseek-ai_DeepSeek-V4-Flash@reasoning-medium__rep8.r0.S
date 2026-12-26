    .text
    .globl dot
    .type dot, @function

dot:
    # Function prologue (not strictly needed, but good practice)
    pushq   %rbp
    movq    %rsp, %rbp

    # Arguments: rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # Use rcx as remaining count, rax as index
    movq    %rdi, %rcx          # rcx = n
    xorl    %eax, %eax          # rax = 0 (index)
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0 (also zeros xmm0)

    # If n < 4, skip vector loop
    cmpq    $4, %rcx
    jl      .Lscalar

.Lvector:
    # Process 4 doubles at a time using 256-bit vectors
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1    # x*y (element-wise)
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate

    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvector

    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [e0+e2, e1+e3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [e1+e3, e1+e3]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = e0+e1+e2+e3

    # If no remainder, return
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar:
    # Process remaining elements (0 to 3) one by one
    # xmm0 already contains partial sum from vector loop (or 0 if n < 4)
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1     # x[i]
    mulsd   (%rdx,%rax,8), %xmm1     # x[i]*y[i]
    addsd   %xmm1, %xmm0             # accumulate
    incq    %rax
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    # Restore frame and return
    popq    %rbp
    ret

.size dot, .-dot
