.section .rodata
.align 32
three:
    .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute half-steps = 2 * tsteps
    shl     $1, %rdi                # rdi = 2 * tsteps
    # r9 = n - 1 (exclusive upper bound for scalar loop)
    lea     -1(%rsi), %r9           # r9 = n - 1
    # r8 = 1 + ((n - 2) & -4) (exclusive upper bound for vector loop)
    mov     %rsi, %r8
    sub     $2, %r8                 # n - 2
    and     $-4, %r8                # (n - 2) & -4
    add     $1, %r8                 # 1 + ((n - 2) & -4)
    # Load constant 3.0 into ymm2 (broadcast to 4 lanes)
    vbroadcastsd three(%rip), %ymm2

.half_step_loop:
    mov     $1, %rax                # i = 1
    cmp     %r8, %rax
    jge     .scalar_loop            # skip vector part if n < 6

.vector_loop:
    # Load src[i-1 .. i+2] (4 doubles starting at i-1)
    vmovupd (%rdx,%rax,8), %ymm0    # actually address = rdx + 8*rax - 8? Wait: we want src[i-1] at index rax=1 -> offset 0.
                                    # But we used (%rdx,%rax,8) which is rdx + 8*rax. That's src[i].
                                    # Need to adjust: load from rdx + 8*rax - 8.
    # Let's recompute addressing carefully.
    # We want:
    #   load1: src + 8*(rax-1) = src + 8*rax - 8
    #   load2: src + 8*rax
    #   load3: src + 8*(rax+1) = src + 8*rax + 8
    # We can use base + index*scale + disp.
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd   (%rdx,%rax,8), %ymm1  # src[i .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%rax,8), %ymm1  # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # store to dst[i .. i+3]
    add     $4, %rax
    cmp     %r8, %rax
    jl      .vector_loop

.scalar_loop:
    cmp     %r9, %rax
    jge     .end_half_step
    # Scalar computation for one element
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0     # divide by 3.0 (xmm2 is low 64 bits of ymm2)
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    inc     %rax
    jmp     .scalar_loop

.end_half_step:
    # Swap src and dst pointers
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .half_step_loop

    vzeroupper
    ret
.size jacobi1d, .-jacobi1d
