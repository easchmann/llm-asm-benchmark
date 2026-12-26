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
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = x
    movq    %rdx, %r14        # r14 = y
    # %xmm0 holds 'a', keep it in %xmm0 throughout

    # Handle the case where n is small (n < 4) with all-scalar path
    cmpq    $4, %r12
    jl      .Lall_scalar

    # We'll use AVX with 4 doubles per iteration (32 bytes).
    # First, align x pointer to 32-byte boundary using scalar prologue.
    # This ensures vmovapd can be used safely on x.
    # For y, we'll use vmovupd to avoid needing alignment.

    # Compute offset to next 32-byte alignment based on x pointer.
    movq    %r13, %rax
    andq    $31, %rax          # offset = x & 31
    shrq    $3, %rax           # offset / 8 = number of doubles to align
    # rax = number of doubles to process in scalar prologue to align x to 32 bytes
    # But we can't process more than n.
    cmpq    %r12, %rax
    jge     .Lall_scalar       # if n <= offset, go to all scalar path

    # rax = number of doubles in scalar prologue
    # Save remaining n
    subq    %rax, %r12        # r12 = remaining n after prologue

    # Scalar prologue
    # rax = count, r13 = x, r14 = y, %xmm0 = a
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
    # r12 = n, r13=x, r14=y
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
    # Vector part: r12 = remaining n (>= 4 after prologue since we only got here if n >= 4)
    # r13 = x (now 32-byte aligned), r14 = y (arbitrary alignment)
    # Use AVX: 4 doubles per iteration
    # r12 = count of doubles remaining
    # We can do floor(r12 / 4) vector iterations, then scalar epilogue for remainder.

    movq    %r12, %r15
    shrq    $2, %r15          # r15 = number of vector iterations
    jz      .Lepilogue

    # Broadcast %xmm0 to %ymm1 for vector multiplication
    vbroadcastsd %xmm0, %ymm1   # ymm1 = a replicated to 4 lanes

.Lvector_loop:
    vmovapd (%r13), %ymm0          # x is aligned, use movapd
    vmulpd  %ymm1, %ymm0, %ymm0    # ymm0 = x_vec * a
    vaddpd  (%r14), %ymm0, %ymm0   # ymm0 = y_vec + ymm0 (unaligned load for y)
    vmovupd %ymm0, (%r14)          # y may be unaligned, use movupd
    addq    $32, %r13
    addq    $32, %r14
    decq    %r15
    jnz     .Lvector_loop

    # Epilogue: scalar for remaining (r12 mod 4) doubles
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
