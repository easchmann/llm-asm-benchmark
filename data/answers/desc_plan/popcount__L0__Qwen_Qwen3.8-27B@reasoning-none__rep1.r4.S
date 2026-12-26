# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .section .text
    .globl popcount
    .type popcount, @function
popcount:
    # Save callee-saved registers we will use
    # rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14    # r14 = n
    movq    %rsi, %r12    # r12 = a
    movq    %rdx, %r13    # r13 = counts

    testq   %r14, %r14
    jz      .Ldone

    # Allocate stack space for temporary mask storage
    # We need 8 bytes * 16 = 128 bytes for 16 64-bit values
    # But we only need 8 unique 128-bit masks (each 16 bytes)
    # Actually, we need 4 unique 128-bit masks, each repeated for 256-bit
    # Let's store the 4 unique 128-bit masks on stack
    # Each 128-bit mask is 16 bytes, so 4 * 16 = 64 bytes
    # We'll store them at rsp+40 (after 5 saved regs = 40 bytes)
    # rsp+40: 0x55555555555555555555555555555555
    # rsp+56: 0x33333333333333333333333333333333
    # rsp+72: 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f
    # rsp+88: 0x0000ffff0000ffff0000ffff0000ffff
    # rsp+104: 0x00000000ffffffff00000000ffffffff
    # rsp+120: 0x000000000000ffff000000000000ffff
    # rsp+136: 0x00000000000000ff00000000000000ff

    movabs  $0x5555555555555555, %rax
    vmovq   %rax, 40(%rsp)      # Low 64 bits
    vmovq   %rax, 48(%rsp)      # High 64 bits
    vmovdqa 40(%rsp), %xmm5

    movabs  $0x3333333333333333, %rax
    vmovq   %rax, 56(%rsp)      # Low 64 bits
    vmovq   %rax, 64(%rsp)      # High 64 bits
    vmovdqa 56(%rsp), %xmm6

    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    vmovq   %rax, 72(%rsp)      # Low 64 bits
    vmovq   %rax, 80(%rsp)      # High 64 bits
    vmovdqa 72(%rsp), %xmm7

    movabs  $0x0000ffff0000ffff, %rax
    vmovq   %rax, 88(%rsp)      # Low 64 bits
    vmovq   %rax, 96(%rsp)      # High 64 bits
    vmovdqa 88(%rsp), %xmm8

    movabs  $0x00000000ffffffff, %rax
    vmovq   %rax, 104(%rsp)     # Low 64 bits
    vmovq   %rax, 112(%rsp)     # High 64 bits
    vmovdqa 104(%rsp), %xmm9

    movabs  $0x000000000000ffff, %rax
    vmovq   %rax, 120(%rsp)     # Low 64 bits
    vmovq   %rax, 128(%rsp)     # High 64 bits
    vmovdqa 120(%rsp), %xmm10

    movabs  $0x00000000000000ff, %rax
    vmovq   %rax, 136(%rsp)     # Low 64 bits
    vmovq   %rax, 144(%rsp)     # High 64 bits
    vmovdqa 136(%rsp), %xmm11

    # Convert 128-bit masks to 256-bit by duplicating
    # vinserti128 $1, xmm_src, ymm_src, ymm_dst
    # But we need to load the 128-bit into a YMM register first
    # Use vmovdqa to load into low 128 bits of YMM, then vinserti128

    vmovdqa 40(%rsp), %ymm5
    vinserti128 $1, %xmm5, %ymm5, %ymm5

    vmovdqa 56(%rsp), %ymm6
    vinserti128 $1, %xmm6, %ymm6, %ymm6

    vmovdqa 72(%rsp), %ymm7
    vinserti128 $1, %xmm7, %ymm7, %ymm7

    vmovdqa 88(%rsp), %ymm8
    vinserti128 $1, %xmm8, %ymm8, %ymm8

    vmovdqa 104(%rsp), %ymm9
    vinserti128 $1, %xmm9, %ymm9, %ymm9

    vmovdqa 120(%rsp), %ymm10
    vinserti128 $1, %xmm10, %ymm10, %ymm10

    vmovdqa 136(%rsp), %ymm11
    vinserti128 $1, %xmm11, %ymm11, %ymm11

    # Main loop
.Lmain_loop:
    cmpq    $4, %r14
    jl      .Ltail_loop

    # Load 4 x 64-bit
    vmovdqu (%r12), %ymm0

    # Popcount
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    vpand   %ymm6, %ymm0, %ymm1
    vpsrlq  $2, %ymm0, %ymm2
    vpand   %ymm6, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm0, %ymm1, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # Reduce 16 nibbles to 1
    vpand   %ymm8, %ymm0, %ymm1
    vpsrlq  $16, %ymm0, %ymm2
    vpand   %ymm8, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    vpand   %ymm9, %ymm0, %ymm1
    vpsrlq  $32, %ymm0, %ymm2
    vpand   %ymm9, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    vpand   %ymm10, %ymm0, %ymm1
    vpsrlq  $48, %ymm0, %ymm2
    vpand   %ymm10, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    vpand   %ymm11, %ymm0, %ymm0

    # Store
    vmovdqu %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jmp     .Lmain_loop

.Ltail_loop:
    testq   %r14, %r14
    jz      .Ldone

    movq    (%r12), %r8

    # Scalar popcount
    movabs  $0x5555555555555555, %r10
    movq    %r8, %r9
    shrq    $1, %r9
    andq    %r10, %r9
    subq    %r9, %r8

    movabs  $0x3333333333333333, %r10
    andq    %r10, %r9
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %r9
    movq    %r9, %r8

    shrq    $4, %r8
    addq    %r9, %r8
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    movabs  $0x0000ffff0000ffff, %r10
    andq    %r10, %r9
    movq    %r8, %r15
    shrq    $16, %r15
    andq    %r10, %r15
    addq    %r15, %r9
    movq    %r9, %r8

    movabs  $0x00000000ffffffff, %r10
    andq    %r10, %r9
    movq    %r8, %r15
    shrq    $32, %r15
    andq    %r10, %r15
    addq    %r15, %r9
    movq    %r9, %r8

    movabs  $0x000000000000ffff, %r10
    andq    %r10, %r9
    movq    %r8, %r15
    shrq    $48, %r15
    andq    %r10, %r15
    addq    %r15, %r9

    movabs  $0x00000000000000ff, %r10
    andq    %r10, %r9

    movq    %r9, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %r14
    jmp     .Ltail_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
