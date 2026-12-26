    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13

    # Save arguments
    mov %rdi, %r12          # tsteps
    mov %rsi, %r13          # n
    mov %rdx, %rbx          # A
    mov %rcx, %r8           # B

    # if n < 3 or tsteps < 1, just return
    cmp $3, %r13
    jl .Lend
    test %r12, %r12
    jle .Lend

    # constant 1/3 in registers for both scalar and vector paths
    movsd .Lone_third(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # tstep loop
    xor %r9, %r9            # t = 0
.Ltloop:
    # First update: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # We process 4 doubles per iteration using AVX
    mov $1, %r10            # i = 1
    mov %r13, %r11
    sub $3, %r11            # n-3, so i+3 <= n-1 when processing 4 at a time
    shr $2, %r11            # number of 4-element groups
    test %r11, %r11
    jle .Lfirst_scalar_all  # if less than 4 elements, skip vector loop

    # Vector loop for first pass
    .Lfirst_vec:
        vmovupd (%rbx,%r10,8), %ymm0       # A[i-1] 
        vmovupd 8(%rbx,%r10,8), %ymm1      # A[i]
        vmovupd 16(%rbx,%r10,8), %ymm2     # A[i+1]
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm2, %ymm0, %ymm0
        vmulpd %ymm3, %ymm0, %ymm0         # divide by 3
        vmovupd %ymm0, (%r8,%r10,8)        # store to B[i]
        add $4, %r10
        dec %r11
        jnz .Lfirst_vec

    # Scalar remainder for first pass
    .Lfirst_scalar_all:
        cmp $1, %r10
        jl .Lsecond_pass
        # do scalar for i = r10 .. n-2
        .Lfirst_scalar:
            vmovsd (%rbx,%r10,8), %xmm0
            vaddsd 8(%rbx,%r10,8), %xmm0, %xmm0
            vaddsd 16(%rbx,%r10,8), %xmm0, %xmm0
            vmulsd %xmm3, %xmm0, %xmm0      # divide by 3
            vmovsd %xmm0, (%r8,%r10,8)
            inc %r10
            cmp %r13, %r10
            jl .Lfirst_scalar

.Lsecond_pass:
    # Second update: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r10            # i = 1
    mov %r13, %r11
    sub $3, %r11            # n-3
    shr $2, %r11            # number of 4-element groups
    test %r11, %r11
    jle .Lsecond_scalar_all

    .Lsecond_vec:
        vmovupd (%r8,%r10,8), %ymm0        # B[i-1]
        vmovupd 8(%r8,%r10,8), %ymm1       # B[i]
        vmovupd 16(%r8,%r10,8), %ymm2      # B[i+1]
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm2, %ymm0, %ymm0
        vmulpd %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%r10,8)       # store to A[i]
        add $4, %r10
        dec %r11
        jnz .Lsecond_vec

    .Lsecond_scalar_all:
        cmp %r13, %r10
        jge .Ltstep_done
        .Lsecond_scalar:
            vmovsd (%r8,%r10,8), %xmm0
            vaddsd 8(%r8,%r10,8), %xmm0, %xmm0
            vaddsd 16(%r8,%r10,8), %xmm0, %xmm0
            vmulsd %xmm3, %xmm0, %xmm0
            vmovsd %xmm0, (%rbx,%r10,8)
            inc %r10
            cmp %r13, %r10
            jl .Lsecond_scalar

.Ltstep_done:
    inc %r9
    cmp %r12, %r9
    jl .Ltloop

.Lend:
    # epilogue
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333
    .text
