    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V x86-64):
    #   rdi = n
    #   xmm0 = a (double)
    #   rsi = x
    #   rdx = y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for 'a' (8 bytes, aligned)
    # We'll store 'a' at [rsp + 8] for alignment (rsp is 16-byte aligned after push/sub)
    # Actually, let's just use a 16-byte allocation and store at [rsp+8] to ensure 8-byte alignment
    # After 5 pushes, rsp is at original_rsp - 40, which is 8-byte aligned.
    # sub $8 makes it 16-byte aligned? No, 40+8=48, not multiple of 16.
    # Let's align properly. 
    # Original rsp % 16 == 8 (before function).
    # After 5 pushes: rsp % 16 == 8 - 40 = 8 - 8 = 0 (if 40 is multiple of 16? 40 is not).
    # 40 = 2*16 + 8. So rsp is at (orig-40). orig%16=8, 40%16=8. (8-8)%16 = 0.
    # So rsp is 16-byte aligned after 5 pushes.
    # sub $8 makes rsp 8-byte aligned.
    # We need 'a' to be at an 8-byte aligned address for vbroadcastsd.
    # If rsp is 16-aligned, rsp+8 is 8-aligned (and 16-aligned? no, rsp+8 is 8 mod 16).
    # vbroadcastsd requires 8-byte alignment. So [rsp+8] is fine.
    # But let's just sub $16 to keep 16-byte alignment of rsp and store at [rsp+8].
    subq    $16, %rsp

    # Store scalar 'a' at [rsp+8] (8-byte aligned)
    movsd   %xmm0, 8(%rsp)

    # Setup registers
    movq    %rsi, %r13      # r13 = x pointer
    movq    %rdx, %r14      # r14 = y pointer
    movq    %rdi, %rcx      # rcx = loop counter (elements remaining)

    # Main loop: process 4 doubles at a time (AVX 256-bit)
.Lmain_loop:
    cmpq    $4, %rcx
    jl      .Lremainder     # If remaining < 4, go to scalar remainder

    # Load 4 doubles from x
    vmovupd (%r13), %ymm1

    # Load 4 doubles from y
    vmovupd (%r14), %ymm2

    # Broadcast 'a' to ymm3
    vbroadcastsd 8(%rsp), %ymm3

    # Compute a * x
    vmulpd    %ymm1, %ymm3, %ymm1

    # Compute a*x + y
    vaddpd    %ymm1, %ymm2, %ymm1

    # Store result to y
    vmovupd   %ymm1, (%r14)

    # Update pointers
    addq      $32, %r13     # 4 doubles * 8 bytes
    addq      $32, %r14

    # Decrement counter
    subq      $4, %rcx

    # Loop back
    cmpq      $4, %rcx
    jge       .Lmain_loop

.Lremainder:
    # Handle remaining 1-3 elements (scalar SSE)
    testq     %rcx, %rcx
    je        .Lend_loop

.Lrem_loop:
    # Load x[i]
    movsd     (%r13), %xmm1

    # Load y[i]
    movsd     (%r14), %xmm2

    # Multiply x[i] by a
    mulsd     8(%rsp), %xmm1

    # Add to y[i]
    addsd     %xmm1, %xmm2

    # Store to y[i]
    movsd     %xmm2, (%r14)

    # Update pointers
    addq      $8, %r13
    addq      $8, %r14

    # Decrement
    subq      $1, %rcx

    # Check if more
    testq     %rcx, %rcx
    jg        .Lrem_loop

.Lend_loop:
    # Restore stack and registers
    addq      $16, %rsp
    popq      %r15
    popq      %r14
    popq      %r13
    popq      %r12
    popq      %rbx

    ret

    .size axpy, .-axpy
