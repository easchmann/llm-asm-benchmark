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

    # Align starting pointers? We'll just handle unaligned with scalar loads
    # and then use AVX (32-byte) vector operations.
    # We'll use AVX with 4 doubles per iteration (32 bytes).

    # We'll do a scalar prologue to align y to 32-byte boundary (and x accordingly),
    # then vector loop, then scalar epilogue.

    # Compute offset to next 32-byte alignment based on y pointer.
    movq    %r14, %rax
    andq    $31, %rax          # offset = y & 31
    shrq    $3, %rax           # offset / 8 = number of doubles to align
    # rax = number of doubles to process in scalar prologue to align y to 32 bytes
    # But we can't process more than n.
    cmpq    %r12, %rax
    jge     1f                 # if n <= offset, go to epilogue (all scalar)

    # rax = number of doubles in scalar prologue
    # Save remaining n
    subq    %rax, %r12        # r12 = remaining n after prologue

    # Scalar prologue
    # r12 = count, r13 = x, r14 = y, %xmm0 = a
    movq    %r12, %rax        # rax = count for prologue
2:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     2b
    jmp     3f

1:
    # All scalar, no vector part
    # r12 is still n (original), r13=x, r14=y
    movq    %r12, %rax
    jz      4f
2a:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     2ab
    jmp     4f
2ab:
    jmp     2a

3:
    # Vector part: r12 = remaining n (multiple of 0, but we want to do as many 4-doubles as possible)
    # r13 = x, r14 = y, now aligned to 32 bytes
    # Use AVX: 4 doubles per iteration
    # r12 = count of doubles remaining
    # We can do floor(r12 / 4) vector iterations, then scalar epilogue for remainder.

    movq    %r12, %r15
    shrq    $2, %r15          # r15 = number of vector iterations
    jz      4f

    # Vector loop
    # r15 = iterations
    # r13 = x, r14 = y, %xmm0 = a
    # Load a into YMM register for broadcast? We can use vbroadcastsd or just multiply with scalar a.
    # Actually, we can keep a in %xmm0 and use vfmulsd? No, that's scalar.
    # Better: broadcast a to YMM, then use vfmadd231pd or vfmulpd + vaddpd.

    # Broadcast %xmm0 to %ymm1
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = a replicated

    # Wait, vbroadcastsd from xmm to ymm is valid in AVX.
    # Actually: vbroadcastsd ymm, xmm/m64
    # Let me redo: load a into a YMM register properly.
    vmovsd  (%rsp), %xmm0     # no, a is already in %xmm0
    # Just use: vfmulsd is scalar. For vector:
    # We can do: vmovsd %xmm0, %xmm1; vbroadcastsd %xmm1, %ymm1
    # But we already have a in %xmm0. Let me just do:
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1

5:
    vmovapd (%r13), %ymm0
    vfmulpd %ymm1, %ymm0, %ymm0    # ymm0 = x_vec * a
    vaddpd  (%r14), %ymm0, %ymm0    # ymm0 = y_vec + ymm0
    vmovapd %ymm0, (%r14)
    addq    $32, %r13
    addq    $32, %r14
    decq    %r15
    jnz     5b

    # Epilogue: scalar for remaining (r12 mod 4) doubles
    # r12 had remaining n before vector loop. After vector loop, remaining = r12 mod 4.
    # Let's recompute: original remaining before vector = saved value.
    # We have r12 = original remaining n. Vector processed 4 * (r12/4).
    # Remaining = r12 mod 4.

    movq    %r12, %r15
    andq    $3, %r15          # r15 = r12 mod 4
    jz      4f

    # Scalar epilogue
    movq    %r15, %rax
6:
    movsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r14), %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     6b

4:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
