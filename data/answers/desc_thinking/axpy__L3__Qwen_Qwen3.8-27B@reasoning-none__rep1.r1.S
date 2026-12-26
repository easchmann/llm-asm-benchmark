# axpy: y[i] += a * x[i] for i in 0..n-1
# Parameters (System V AMD64 ABI):
#   %rdi = n
#   %xmm0 = a (passed in SSE register)
#   %rsi = x
#   %rdx = y

    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move parameters to callee-saved/working registers
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # x
    movq    %rdx, %r14        # y
    # %xmm0 holds 'a', keep it in %xmm0 throughout

    # We'll use AVX with 4 doubles per iteration (32 bytes).
    # Handle unaligned case with scalar prologue to align y to 32-byte boundary.

    # Compute offset to next 32-byte alignment based on y pointer.
    movq    %r14, %rax
    andq    $31, %rax          # offset = y & 31
    shrq    $3, %rax           # offset / 8 = number of doubles to align
    # rax = number of doubles to process in scalar prologue to align y to 32 bytes
    # But we can't process more than n.
    cmpq    %r12, %rax
    jge     .Lall_scalar       # if n <= offset, go to all scalar path

    # rax = number of doubles in scalar prologue
    # Save remaining n
    subq    %rax, %r12        # r12 = remaining n after prologue

    # Scalar prologue
    # r12 = count, r13 = x, r14 = y, %xmm0 = a
    movq    %r12, %rax        # rax = count for prologue
.Lprologue:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     .Lprologue
    jmp     .Lvector_setup

.Lall_scalar:
    # All scalar, no vector part
    # r12 is still n (original), r13=x, r14=y
    movq    %r12, %rax
    jz      .Lepilogue
.Lscalar_loop:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     .Lscalar_loop
    jmp     .Lepilogue

.Lvector_setup:
    # Vector part: r12 = remaining n
    # r13 = x, r14 = y, now aligned to 32 bytes
    # Use AVX: 4 doubles per iteration
    # r12 = count of doubles remaining
    # We can do floor(r12 / 4) vector iterations, then scalar epilogue for remainder.

    movq    %r12, %r15
    shrq    $2, %r15          # r15 = number of vector iterations
    jz      .Lepilogue

    # Broadcast %xmm0 to %ymm1 for vector multiplication
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = a replicated to 4 lanes

    # Save the scale factor in a callee-saved XMM? We don't need to; %xmm0 is available.
    # But note: %ymm1 uses the lower 128 bits as xmm1, which is fine since we don't need xmm1 later.

.Lvector_loop:
    vmovapd (%r13), %ymm0
    vfmulpd %ymm1, %ymm0, %ymm0    # ymm0 = x_vec * a
    vaddpd  (%r14), %ymm0, %ymm0   # ymm0 = y_vec + ymm0
    vmovapd %ymm0, (%r14)
    addq    $32, %r13
    addq    $32, %r14
    decq    %r15
    jnz     .Lvector_loop

    # Epilogue: scalar for remaining (r12 mod 4) doubles
    # r12 had remaining n before vector loop. After vector loop, remaining = r12 mod 4.
    # Recompute: original remaining before vector = r12. Vector processed 4 * (r12/4).
    # Remaining = r12 mod 4.

    movq    %r12, %r15
    andq    $3, %r15          # r15 = r12 mod 4
    jz      .Lepilogue

    # Scalar epilogue
    movq    %r15, %rax
.Lepilogue_scalar:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     .Lepilogue_scalar

.Lepilogue:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
