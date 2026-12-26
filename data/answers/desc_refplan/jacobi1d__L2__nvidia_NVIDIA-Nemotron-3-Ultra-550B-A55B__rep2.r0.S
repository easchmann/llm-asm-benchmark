.section .rodata
.align 32
const_three:
    .quad 0x4008000000000000  # 3.0 as double
    .quad 0x4008000000000000
    .quad 0x4008000000000000
    .quad 0x4008000000000000

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shl     $1, %rdi                   # rdi = 2 * tsteps (half-steps)

    mov     %rsi, %r8
    sub     $2, %r8                    # r8 = n - 2
    and     $-4, %r8                   # r8 = (n - 2) & -4
    add     $1, %r8                    # r8 = 1 + ((n - 2) & -4)  (vector loop limit)

    mov     %rsi, %r9
    dec     %r9                        # r9 = n - 1  (scalar loop limit)

    vbroadcastsd const_three(%rip), %ymm2   # ymm2 = 3.0 in all four lanes

.half_step_loop:
    test    %rdi, %rdi
    je      .done

    mov     $1, %rax                   # i = 1

.vector_loop:
    cmp     %r8, %rax
    jge     .scalar_loop

    # Load three overlapping vectors from source (rdx)
    vmovupd -8(%rdx,%rax,8), %ymm0     # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%rdx,%rax,8), %ymm1       # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3      # A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0        # divide by 3.0

    vmovupd %ymm0, (%rcx,%rax,8)       # store to destination (rcx)

    add     $4, %rax
    jmp     .vector_loop

.scalar_loop:
    cmp     %r9, %rax
    jge     .swap_pointers

    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  8(%rdx,%rax,8), %xmm3

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0        # xmm2 low 64 bits = 3.0

    vmovsd  %xmm0, (%rcx,%rax,8)

    inc     %rax
    jmp     .scalar_loop

.swap_pointers:
    xchg    %rdx, %rcx                 # swap source and destination
    dec     %rdi
    jmp     .half_step_loop

.done:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
