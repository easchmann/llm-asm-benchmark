.section .rodata
.align 32
three_vec:
    .double 3.0, 3.0, 3.0, 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    shl     $1, %rdi                # rdi = 2 * tsteps (half-step count)
    mov     %rsi, %r9               # r9 = n
    dec     %r9                     # r9 = n - 1 (scalar loop bound, exclusive)
    mov     %rsi, %r8
    sub     $2, %r8                 # r8 = n - 2
    and     $-4, %r8                # r8 = (n - 2) & -4
    add     $1, %r8                 # r8 = 1 + ((n - 2) & -4) (vector loop bound, exclusive)

    vbroadcastsd three_vec(%rip), %ymm2   # ymm2 = 3.0 in all four lanes

.half_step:
    mov     $1, %rax                # i = 1
    cmp     %r8, %rax
    jge     .scalar_loop            # skip vector loop if no full 4-element chunks

.vector_loop:
    /* Load three overlapping vectors:
       v0 = src[i-1 .. i+2]
       v1 = src[i   .. i+3]
       v2 = src[i+1 .. i+4] */
    vmovupd -8(%rdx,%rax,8), %ymm0      # v0
    vmovupd     (%rdx,%rax,8), %ymm1    # v1
    vaddpd  %ymm1, %ymm0, %ymm0         # v0+v1
    vmovupd  8(%rdx,%rax,8), %ymm1      # v2
    vaddpd  %ymm1, %ymm0, %ymm0         # v0+v1+v2
    vdivpd  %ymm2, %ymm0, %ymm0         # /3.0
    vmovupd %ymm0, (%rcx,%rax,8)        # store to dst[i .. i+3]

    add     $4, %rax                    # i += 4
    cmp     %r8, %rax
    jl      .vector_loop

.scalar_loop:
    cmp     %r9, %rax
    jge     .half_step_done
    /* Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd      (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0         # divide low lane by 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .scalar_loop

.half_step_done:
    xchg    %rdx, %rcx                  # swap src and dst pointers
    dec     %rdi
    jnz     .half_step

    vzeroupper
    ret
.size jacobi1d, .-jacobi1d
