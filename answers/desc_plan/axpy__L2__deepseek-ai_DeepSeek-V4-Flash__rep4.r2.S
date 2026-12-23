.globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Keep a copy of a in xmm3 for scalar/SSE use
    movapd %xmm0, %xmm3

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute main loop count: n / 8
    movq %rdi, %rax
    shrq $3, %rax           # rax = n / 8

    # Save remainder: n & 7
    movq %rdi, %rcx
    andq $7, %rcx           # rcx = n % 8

    # Main AVX loop
    testq %rax, %rax
    jz .Lmain_done

    xorq %r8, %r8           # loop index (byte offset)
.Lmain_loop:
    # Load x[offset] and y[offset]
    vmovapd (%rsi, %r8), %ymm1   # 64 bytes = 8 doubles
    vmovapd (%rdx, %r8), %ymm2
    # y = a*x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2
    # Store result back
    vmovapd %ymm2, (%rdx, %r8)
    # Increment offset by 64 bytes
    addq $64, %r8
    decq %rax
    jnz .Lmain_loop
.Lmain_done:

    # Handle remainder (rcx = n % 8)
    testq %rcx, %rcx
    jz .Ldone

    # If remainder >= 4, do one SSE2 chunk
    cmpq $4, %rcx
    jb .Lscalar_start

    # SSE2 loop for 4 elements
    movapd (%rsi, %r8), %xmm1    # 32 bytes = 4 doubles
    movapd (%rdx, %r8), %xmm2
    mulpd %xmm3, %xmm1           # x * a (xmm3 has a duplicated for SSE)
    addpd %xmm1, %xmm2
    movapd %xmm2, (%rdx, %r8)
    addq $32, %r8
    subq $4, %rcx

.Lscalar_start:
    # Scalar loop for remaining elements
.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone
    movsd (%rsi, %r8), %xmm1
    movsd (%rdx, %r8), %xmm2
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx, %r8)
    addq $8, %r8
    decq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
