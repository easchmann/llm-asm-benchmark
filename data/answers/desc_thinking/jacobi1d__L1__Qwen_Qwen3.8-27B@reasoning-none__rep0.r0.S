	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.align 16

# System V x86-64 calling convention:
#   rdi = tsteps (long)
#   rsi = n (long)
#   rdx = A (double*)
#   rcx = B (double*)
#
# We use:
#   rbx = n
#   r12 = tsteps
#   r13 = A
#   r14 = B
#   r15 = loop variable i (for inner loops)
#
# Registers for SSE:
#   xmm0, xmm1, xmm2, xmm3 for computation
#   xmm4, xmm5 for temporaries if needed

# We'll use the scalar approach for clarity and correctness,
# but the problem says we can use SSE2/AVX/AVX2. Let's do a simple
# scalar loop first for correctness, then we could vectorize.
# Actually, let's just do scalar to keep it simple and correct.

jacobi1d:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbx, rsi        # rbx = n
    mov     r12, rdi        # r12 = tsteps
    mov     r13, rdx        # r13 = A
    mov     r14, rcx        # r14 = B

    # Save xmm registers we will clobber (xmm0-xmm7 are caller-saved, 
    # but we should be careful. Actually, in System V, xmm0-xmm7 are caller-saved,
    # so we don't need to save them, but let's be safe and not use too many.
    # Actually, for scalar we only need a few.

    # tsteps loop
    # We need to handle tsteps = 0? The problem says tsteps >= 1, so we can assume at least 1.
    # But let's still check for 0 just in case.

    test    r12, r12
    jle     .Ldone

.Ltsteps_loop:
    # Inner loop 1: compute B[i] from A
    # i goes from 1 to n-2
    # If n <= 2, the inner loop doesn't execute. n >= 3, so n-2 >= 1.
    # Actually n >= 3, so n-2 >= 1, and we iterate from 1 to n-2 (inclusive).
    # That's n-2 iterations.

    mov     r15, 1          # i = 1
    cmp     r15, rbx
    jge     .Lskip_inner1   # if 1 >= n, skip (but n >= 3 so this won't happen)

.Linner1_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # A is in r13, B is in r14
    # A[i-1] is at A + (i-1)*8 = r13 + (r15-1)*8
    # A[i]   is at A + i*8 = r13 + r15*8
    # A[i+1] is at A + (i+1)*8 = r13 + (r15+1)*8

    # Let's compute addresses
    # Use r8 as temp for addressing
    mov     r8, r15
    dec     r8              # r8 = i-1
    mov     r9, r13
    lea     r9, [r9 + r8*8]  # r9 = &A[i-1]

    # Load A[i-1] into xmm0
    movsd   xmm0, [r9]

    # A[i]: r13 + r15*8
    lea     r10, [r13 + r15*8]  # r10 = &A[i]
    movsd   xmm1, [r10]

    # A[i+1]: r13 + (r15+1)*8
    mov     r11, r15
    inc     r11
    lea     r11, [r13 + r11*8]  # r11 = &A[i+1]
    movsd   xmm2, [r11]

    # Sum: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd   xmm0, xmm1
    addsd   xmm0, xmm2

    # Divide by 3: multiply by 1/3 to avoid division
    # 1.0/3.0 = 0.3333333333333333...
    # As a double: 0x3FD5555555555555
    mov     r8, 0x3FD5555555555555
    movq    xmm3, r8
    mulsd   xmm0, xmm3

    # Store into B[i]: r14 + r15*8
    lea     r10, [r14 + r15*8]
    movsd   [r10], xmm0

    inc     r15
    cmp     r15, rbx
    jl      .Linner1_loop

.Lskip_inner1:
    # Inner loop 2: compute A[i] from B
    mov     r15, 1
    cmp     r15, rbx
    jge     .Lskip_inner2

.Linner2_loop:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # B is in r14, A is in r13

    mov     r8, r15
    dec     r8
    lea     r9, [r14 + r8*8]  # &B[i-1]
    movsd   xmm0, [r9]

    lea     r10, [r14 + r15*8]  # &B[i]
    movsd   xmm1, [r10]

    mov     r11, r15
    inc     r11
    lea     r11, [r14 + r11*8]  # &B[i+1]
    movsd   xmm2, [r11]

    addsd   xmm0, xmm1
    addsd   xmm0, xmm2

    mov     r8, 0x3FD5555555555555
    movq    xmm3, r8
    mulsd   xmm0, xmm3

    lea     r10, [r13 + r15*8]  # &A[i]
    movsd   [r10], xmm0

    inc     r15
    cmp     r15, rbx
    jl      .Linner2_loop

.Lskip_inner2:
    dec     r12
    test    r12, r12
    jnz     .Ltsteps_loop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

.size	jacobi1d, .-jacobi1d
