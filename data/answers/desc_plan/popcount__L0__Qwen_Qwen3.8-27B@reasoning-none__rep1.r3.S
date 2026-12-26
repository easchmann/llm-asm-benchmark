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

    # Allocate stack space for temporary mask storage (128 bytes)
    # This is above the saved registers
    # We will use the area from rsp to rsp+127 for masks
    # But rsp points to saved r15. So the area is from rsp+8 to rsp+8+127?
    # Let's just use specific offsets from rsp.
    # Since we pushed 5 regs, rsp points to r15.
    # The saved registers are at:
    # rsp+0: r15
    # rsp+8: r14
    # rsp+16: r13
    # rsp+24: r12
    # rsp+32: rbx
    # We can use rsp+40 onwards for masks, but we need to be careful with alignment for AVX.
    # Actually, let's just store masks at fixed offsets from rsp, ensuring they don't collide with saved regs.
    # Saved regs end at rsp+39 (since 5*8=40 bytes).
    # So we can use rsp+40 onwards.
    # But let's just use the red zone? No, we are using AVX, and we might push more? No, we don't push more.
    # But to be safe, let's use specific offsets.

    # Let's construct masks using vmovq and vinserti128 or vpshufd.
    # Better: Use vpmovzxbd? No.
    # Let's use the stack to load 128-bit values.
    
    # We need to store 128-bit constants.
    # Let's store two 64-bit halves for each 128-bit mask.
    
    # Mask 0x55555555555555555555555555555555 (128-bit)
    movabs  $0x5555555555555555, %rax
    vmovq   %rax, 40(%rsp)      # Low 64 bits
    vmovq   %rax, 48(%rsp)      # High 64 bits
    vmovdqa 40(%rsp), %xmm5
    vinserti128 $1, %xmm5, %xmm5, %ymm5

    # Mask 0x33333333333333333333333333333333
    movabs  $0x3333333333333333, %rax
    vmovq   %rax, 64(%rsp)
    vmovq   %rax, 72(%rsp)
    vmovdqa 64(%rsp), %xmm6
    vinserti128 $1, %xmm6, %xmm6, %ymm6

    # Mask 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f
    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    vmovq   %rax, 88(%rsp)
    vmovq   %rax, 96(%rsp)
    vmovdqa 88(%rsp), %xmm7
    vinserti128 $1, %xmm7, %xmm7, %ymm7

    # Mask 0x0000ffff0000ffff0000ffff0000ffff
    movabs  $0x0000ffff0000ffff, %rax
    vmovq   %rax, 112(%rsp)
    vmovq   %rax, 120(%rsp)
    vmovdqa 112(%rsp), %xmm8
    vinserti128 $1, %xmm8, %xmm8, %ymm8

    # Mask 0x00000000ffffffff00000000ffffffff
    movabs  $0x00000000ffffffff, %rax
    vmovq   %rax, 136(%rsp)
    vmovq   %rax, 144(%rsp)
    vmovdqa 136(%rsp), %xmm9
    vinserti128 $1, %xmm9, %xmm9, %ymm9

    # Mask 0x000000000000ffff000000000000ffff
    movabs  $0x000000000000ffff, %rax
    vmovq   %rax, 160(%rsp)
    vmovq   %rax, 168(%rsp)
    vmovdqa 160(%rsp), %xmm10
    vinserti128 $1, %xmm10, %xmm10, %ymm10

    # Mask 0x00000000000000ff00000000000000ff
    movabs  $0x00000000000000ff, %rax
    vmovq   %rax, 184(%rsp)
    vmovq   %rax, 192(%rsp)
    vmovdqa 184(%rsp), %xmm11
    vinserti128 $1, %xmm11, %xmm11, %ymm11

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
