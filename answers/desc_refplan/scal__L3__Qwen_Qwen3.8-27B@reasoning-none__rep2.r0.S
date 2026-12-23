    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    movq    %rdi, %rcx        # rcx = n
    # Compute vector part size: n rounded down to multiple of 4
    movq    %rcx, %rax
    andq    $-4, %rax         # rax = n & -4

    # Store a to stack for broadcast
    pushq   %rbx
    subq    $16, %rsp         # align to 16 bytes
    movsd   %xmm0, 0(%rsp)    # store a

    # Broadcast a to ymm0
    vbroadcastsd 0(%rsp), %ymm0

    # Vector loop: process 4 doubles at a time
    # rax = number of elements in vector part
    movq    %rax, %r8
    shrq    $2, %r8           # r8 = number of AVX chunks

.Lvec:
    testq   %r8, %r8
    je      .Lvec_end
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %r8
    jmp     .Lvec

.Lvec_end:
    # Scalar loop for remaining elements
    # remaining = n - (n & -4)
    movq    %rcx, %rcx
    subq    %rax, %rcx        # rcx = remaining count

.Lscal:
    testq   %rcx, %rcx
    je      .Lend
    vmovsd  (%rsi), %xmm1
    vmulsd  0(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lscal

.Lend:
    vzeroupper
    addq    $16, %rsp
    popq    %rbx
    ret

    .size scal, .-scal
