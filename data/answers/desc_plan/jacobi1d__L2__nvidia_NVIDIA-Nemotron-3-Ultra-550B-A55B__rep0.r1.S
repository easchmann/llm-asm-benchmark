.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Broadcast 1/3 to all four lanes of YMM0 (also sets XMM0 lower 64 bits)
    vbroadcastsd %ymm0, one_third(%rip)

    # Initialize loop limits
    movq %rdi, %r11          # %r11 = tsteps (outer loop counter)
    movq %rsi, %r9           # %r9 = n
    subq $5, %r9             # %r9 = limit_vec = n-5
    movq %rsi, %r10
    subq $2, %r10            # %r10 = limit_scalar = n-2

outer_loop:
    # ===== First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 =====
    movq $1, %rax            # i = 1
    cmpq %r9, %rax
    jg scalar1               # skip vector loop if 1 > n-5

vec_loop1:
    vmovupd -8(%rdx,%rax,8), %ymm1   # A[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm2     # A[i   .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3    # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm2, %ymm1       # %ymm1 = %ymm1 + %ymm2
    vaddpd %ymm1, %ymm3, %ymm1       # %ymm1 = %ymm1 + %ymm3
    vmulpd %ymm1, %ymm0, %ymm1       # multiply by 1/3
    vmovupd %ymm1, (%rcx,%rax,8)     # store to B[i .. i+3]
    addq $4, %rax
    cmpq %r9, %rax
    jle vec_loop1

scalar1:
    vzeroupper                        # avoid AVX→SSE transition penalty
    cmpq %r10, %rax
    jg end_first

scalar_loop1:
    movsd -8(%rdx,%rax,8), %xmm1
    addsd (%rdx,%rax,8), %xmm1
    addsd 8(%rdx,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%rax,8)
    incq %rax
    cmpq %r10, %rax
    jle scalar_loop1

end_first:

    # ===== Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 =====
    movq $1, %rax
    cmpq %r9, %rax
    jg scalar2

vec_loop2:
    vmovupd -8(%rcx,%rax,8), %ymm1   # B[i-1 .. i+2]
    vmovupd (%rcx,%rax,8), %ymm2     # B[i   .. i+3]
    vmovupd 8(%rcx,%rax,8), %ymm3    # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm3, %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)     # store to A[i .. i+3]
    addq $4, %rax
    cmpq %r9, %rax
    jle vec_loop2

scalar2:
    vzeroupper
    cmpq %r10, %rax
    jg end_second

scalar_loop2:
    movsd -8(%rcx,%rax,8), %xmm1
    addsd (%rcx,%rax,8), %xmm1
    addsd 8(%rcx,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    incq %rax
    cmpq %r10, %rax
    jle scalar_loop2

end_second:

    decq %r11
    jnz outer_loop
    ret

.size jacobi1d, .-jacobi1d
