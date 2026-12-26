    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13

    # Set scalar constant 1/3 in xmm15 and vector broadcast in ymm0
    movsd .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm0

    # Compute fixed loop bounds:
    #   r10 = n-2   (last interior index)
    #   r13 = n-3   (last index for scalar tail loop)
    #   r12 = n-9   (last start index for vector loop, may be negative)
    movq %rsi, %r10
    subq $2, %r10          # r10 = n-2
    movq %r10, %r13
    subq $1, %r13          # r13 = n-3
    movq %rsi, %r12
    subq $9, %r12          # r12 = n-9

.Ltstep_loop:
    # ----- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3, i = 1..n-2 -----

    # Scalar for i = 1
    movsd (%rdx), %xmm1
    movsd 8(%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, 8(%rcx)

    # Scalar for i = n-2
    movsd -8(%rdx,%r10,8), %xmm1
    movsd (%rdx,%r10,8), %xmm2
    movsd 8(%rdx,%r10,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, (%rcx,%r10,8)

    # Vector loop: i = 2, 10, 18, ... while i <= n-9
    movq $2, %r11
    cmpq %r11, %r12
    jl .Lphase1_no_vector
.Lphase1_vector:
    vmovupd -8(%rdx,%r11,8), %ymm1   # A[i-1 .. i+6]
    vmovupd (%rdx,%r11,8), %ymm2     # A[i   .. i+7]
    vmovupd 8(%rdx,%r11,8), %ymm3    # A[i+1 .. i+8]
    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)     # B[i .. i+7]
    addq $8, %r11
    cmpq %r11, %r12
    jge .Lphase1_vector
.Lphase1_no_vector:

    # Scalar tail: process i while i <= n-3
    cmpq %r13, %r11
    jg .Lphase1_done
.Lphase1_tail:
    movsd -8(%rdx,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    movsd 8(%rdx,%r11,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, (%rcx,%r11,8)
    incq %r11
    cmpq %r13, %r11
    jle .Lphase1_tail
.Lphase1_done:

    # ----- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3, i = 1..n-2 -----
    # Use r8 = B (source), r9 = A (destination)
    movq %rcx, %r8
    movq %rdx, %r9

    # Scalar for i = 1
    movsd (%r8), %xmm1
    movsd 8(%r8), %xmm2
    movsd 16(%r8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, 8(%r9)

    # Scalar for i = n-2
    movsd -8(%r8,%r10,8), %xmm1
    movsd (%r8,%r10,8), %xmm2
    movsd 8(%r8,%r10,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, (%r9,%r10,8)

    # Vector loop
    movq $2, %r11
    cmpq %r11, %r12
    jl .Lphase2_no_vector
.Lphase2_vector:
    vmovupd -8(%r8,%r11,8), %ymm1
    vmovupd (%r8,%r11,8), %ymm2
    vmovupd 8(%r8,%r11,8), %ymm3
    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%r11,8)
    addq $8, %r11
    cmpq %r11, %r12
    jge .Lphase2_vector
.Lphase2_no_vector:

    # Scalar tail
    cmpq %r13, %r11
    jg .Lphase2_done
.Lphase2_tail:
    movsd -8(%r8,%r11,8), %xmm1
    movsd (%r8,%r11,8), %xmm2
    movsd 8(%r8,%r11,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, (%r9,%r11,8)
    incq %r11
    cmpq %r13, %r11
    jle .Lphase2_tail
.Lphase2_done:

    # Loop over tsteps
    decq %rdi
    jnz .Ltstep_loop

    # Restore callee-saved registers and return
    popq %r13
    popq %r12
    popq %rbp
    ret

    .section .rodata
.LC0:
    .double 0.3333333333333333333333
