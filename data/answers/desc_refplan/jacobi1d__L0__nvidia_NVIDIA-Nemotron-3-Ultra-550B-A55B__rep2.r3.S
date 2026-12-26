.code64
.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shl     $1, %rdi                  # half-steps = 2 * tsteps

    mov     %rsi, %r8                 # n
    sub     $2, %r8                   # n-2
    and     $-4, %r8                  # (n-2) & -4
    add     $1, %r8                   # end_vec = 1 + ((n-2) & -4)

    mov     %rsi, %r9
    dec     %r9                       # n_minus_1 = n-1

    vmovapd .LC3(%rip), %ymm2         # ymm2 = {3.0, 3.0, 3.0, 3.0}

.L_half_step_loop:
    test    %rdi, %rdi
    jz      .L_end

    mov     $1, %rax                  # i = 1

    cmp     %r8, %rax
    jge     .L_scalar_loop

.L_vector_loop:
    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0    # v0 = src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1      # v1 = src[i .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3     # v2 = src[i+1 .. i+4]

    vaddpd  %ymm1, %ymm0, %ymm0       # v0 += v1
    vaddpd  %ymm3, %ymm0, %ymm0       # v0 += v2
    vdivpd  %ymm2, %ymm0, %ymm0       # v0 /= 3.0

    vmovupd %ymm0, (%rcx,%rax,8)      # dst[i .. i+3] = v0

    add     $4, %rax
    cmp     %r8, %rax
    jl      .L_vector_loop

.L_scalar_loop:
    cmp     %r9, %rax
    jge     .L_half_step_done

    # Scalar update for one interior element
    vmovsd  -8(%rdx,%rax,8), %xmm0    # src[i-1]
    vmovsd  (%rdx,%rax,8), %xmm1      # src[i]
    vmovsd  8(%rdx,%rax,8), %xmm3     # src[i+1]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0       # divide by 3.0 (low lane of ymm2)

    vmovsd  %xmm0, (%rcx,%rax,8)      # dst[i]

    inc     %rax
    jmp     .L_scalar_loop

.L_half_step_done:
    # Swap source and destination pointers
    mov     %rdx, %r10
    mov     %rcx, %rdx
    mov     %r10, %rcx

    dec     %rdi
    jmp     .L_half_step_loop

.L_end:
    vzeroupper
    ret

jacobi1d_end:
.size jacobi1d, jacobi1d_end - jacobi1d

.section .rodata
.align 32
.LC3:
    .double 3.0, 3.0, 3.0, 3.0
