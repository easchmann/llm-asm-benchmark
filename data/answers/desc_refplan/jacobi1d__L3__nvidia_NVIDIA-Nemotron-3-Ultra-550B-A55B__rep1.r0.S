.section .rodata
.align 32
three_vec:
    .double 3.0, 3.0, 3.0, 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shl     $1, %rdi                # half-steps = 2 * tsteps

    # r8 = 1 + ((n - 2) & -4)  (end of vector loop, exclusive)
    mov     %rsi, %rax
    sub     $2, %rax
    and     $-4, %rax
    add     $1, %rax
    mov     %rax, %r8

    # r9 = n - 1  (end of interior, exclusive for scalar loop)
    mov     %rsi, %r9
    dec     %r9

    # broadcast 3.0 to ymm2
    vmovapd three_vec(%rip), %ymm2

.half_step:
    # Vectorized part: process 4 doubles per iteration, i = 1,5,9,... while i < r8
    mov     $1, %rax
.vec_loop:
    cmp     %r8, %rax
    jge     .scalar_loop

    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1], src[i], src[i+1], src[i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i], src[i+1], src[i+2], src[i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3       # src[i+1], src[i+2], src[i+3], src[i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0         # divide by 3.0

    vmovupd %ymm0, (%rcx,%rax,8)        # store to dst[i..i+3]

    add     $4, %rax
    jmp     .vec_loop

.scalar_loop:
    # Scalar part: process remaining interior indices i while i < r9 (i.e., i <= n-2)
    cmp     %r9, %rax
    jge     .end_half_step

    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0# + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0         # / 3.0 (xmm2 is low 64 bits of ymm2)

    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]

    inc     %rax
    jmp     .scalar_loop

.end_half_step:
    # Swap source and destination pointers
    xchg    %rdx, %rcx

    dec     %rdi
    jnz     .half_step

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
