.section .rodata
.align 8
.LCONST:
    .double 0x1.5555555555555p-2  # 1.0/3.0 in double precision hex float

.section .text
.globl jacobi1d
.type jacobi1d, @function

# Macro for the inner Jacobi loop: updates dst[1..n-2] from src.
# Arguments: \src = source array base pointer (in a register)
#            \dst = destination array base pointer (in a register)
# Uses: %rsi, %rdi, %rax, %r8, %r9, %ymm0, %ymm1, %ymm2, %ymm15, %xmm0, %xmm15
# Assumes %r13 holds n, %ymm15 holds 1/3 in all lanes.
.macro INNER_LOOP src dst
    mov \src, %rsi
    mov \dst, %rdi

    # Byte offset for i = 1 (since each double is 8 bytes)
    mov $8, %r8

    # Vectorized part: process 4 elements per iteration (AVX2, 256-bit)
    # vector_count = (n - 2) >> 2
    mov %r13, %rax
    sub $2, %rax
    shr $2, %rax
    test %rax, %rax
    jz 1\@

2\@:
    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rsi, %r8), %ymm0
    vmovupd (%rsi, %r8), %ymm1
    vmovupd 8(%rsi, %r8), %ymm2
    # Sum them
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    # Multiply by 1/3
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rdi, %r8)

    add $32, %r8          # advance by 4 doubles (32 bytes)
    dec %rax
    jnz 2\@b

1\@:
    # Scalar remainder loop for the last (n-2) % 4 elements
    # end_offset = (n-2) * 8
    mov %r13, %r9
    sub $2, %r9
    imul $8, %r9

    cmp %r8, %r9
    jl 3\@                # if current offset > end_offset, skip

4\@:
    vmovsd -8(%rsi, %r8), %xmm0
    vaddsd (%rsi, %r8), %xmm0, %xmm0
    vaddsd 8(%rsi, %r8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0   # multiply by 1/3 (low lane of ymm15)
    vmovsd %xmm0, (%rdi, %r8)

    add $8, %r8
    cmp %r8, %r9
    jle 4\@b

3\@:
.endm

jacobi1d:
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    # Broadcast 1/3 to all lanes of ymm15
    vbroadcastsd .LCONST(%rip), %ymm15

    # Outer loop over time steps
    test %r12, %r12
    jle .Lend_outer

.Louter_loop:
    # First half-step: B from A
    INNER_LOOP %r14, %r15
    # Second half-step: A from B
    INNER_LOOP %r15, %r14

    dec %r12
    jnz .Louter_loop

.Lend_outer:
    # Clean up AVX state (good practice before returning)
    vzeroupper

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size jacobi1d, .-jacobi1d
