    .globl scal

scal:
    # n in rdi, x in rsi, a in xmm0
    # Compute the vector part limit: (n & -4) i.e., floor to multiple of 4
    # We'll process in chunks of 4 doubles (32 bytes) using YMM registers.

    # Save n so we can use it later for the scalar tail
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n rounded down to multiple of 4 (vector limit)

    # Broadcast a (in xmm0) to ymm0 using stack temporary
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)      # store a to stack
    vbroadcastsd (%rsp), %ymm0 # ymm0 = broadcast of a
    addq    $16, %rsp

    # Vector loop: process 4 doubles at a time
    # i = 0, limit = rax (n & -4)
    movq    $0, %rcx            # index i
    movq    %rsi, %rdx          # rdx = x pointer (we'll use as base)

vector_loop:
    cmpq    %rax, %rcx
    jge     scalar_loop         # if i >= vector limit, go to scalar part

    # Load 4 doubles from x + 8*rcx
    vmovupd (%rdx, %rcx, 8), %ymm1
    # Multiply by a (in ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    jmp     vector_loop

scalar_loop:
    # Scalar part: process remaining elements (n - rax) elements, starting at index rax
    # Current index is in rcx, remaining = n - rcx = original n - rax
    movq    %rdi, %r9           # r9 = n (original)
    cmpq    %r9, %rcx
    jge     done

    # x pointer is in rdx
scalar_inner:
    # Load x[rcx], multiply by a, store back
    movsd   (%rdx, %rcx, 8), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = x[rcx] * a
    movsd   %xmm1, (%rdx, %rcx, 8)

    addq    $1, %rcx
    cmpq    %r9, %rcx
    jl      scalar_inner

done:
    vzeroupper
    ret
