    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
L0_2x4:
    .double 0.2, 0.2, 0.2, 0.2
    .text

jacobi2d:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $8, %rsp

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rsi, %r12       # r12 = n
    movq %rdx, %r14       # r14 = A
    movq %rcx, %r15       # r15 = B

    # rbx = n * 8 (bytes per row)
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %rbx

    # ymm0 = broadcast 0.2
    vmovapd L0_2x4(%rip), %ymm0

    # Total sweeps = 2 * tsteps
    movq %rdi, %rax
    shlq $1, %rax
    movq %rax, %r13

    # Initial src/dst
    movq %r14, %rsi       # rsi = A (src)
    movq %r15, %rdi       # rdi = B (dst)

.Lsweep_loop:
    # rsi = src base, rdi = dst base, rbx = n*8, r12 = n

    # Row loop counter: n-2 interior rows
    movq %r12, %r8
    subq $2, %r8

    # Start at row 1
    leaq (%rsi, %rbx), %r10    # r10 = &src[1*n]
    leaq (%rdi, %rbx), %r11    # r11 = &dst[1*n]

.Lrow_loop:
    # r10 = &src[i*n], r11 = &dst[i*n] for current interior row i

    # m = n - 2 (number of interior columns)
    movq %r12, %rax
    subq $2, %rax

    # Vector iterations = (n-2) / 8
    movq %rax, %rcx
    andq $-8, %rcx
    shrq $3, %rcx

    # Set up pointers (all pointing to column 1)
    leaq 8(%r10), %r9          # r9 = &src[i*n + 1] (center row)

    movq %r9, %r7
    subq %rbx, %r7             # r7 = &src[(i-1)*n + 1] (up row)

    movq %r9, %r14
    addq %rbx, %r14            # r14 = &src[(i+1)*n + 1] (down row)

    leaq 8(%r11), %rdx         # rdx = &dst[i*n + 1]

    # --- AVX vector loop (8 doubles per iteration) ---
    testq %rcx, %rcx
    jz .Lskip_vec

.Lvec_loop:
    vmovupd -8(%r9), %ymm1        # left  (cols j-1 .. j+6)
    vmovupd (%r9), %ymm2          # center (cols j .. j+7)
    vmovupd 8(%r9), %ymm3         # right (cols j+1 .. j+8)
    vmovupd (%r7), %ymm4          # up   (row i-1, cols j .. j+7)
    vmovupd (%r14), %ymm5         # down (row i+1, cols j .. j+7)
    vaddpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq $64, %r9
    addq $64, %r7
    addq $64, %r14
    addq $64, %rdx
    decq %rcx
    jnz .Lvec_loop

.Lskip_vec:
    # --- Scalar tail (remaining (n-2) % 8 elements) ---
    andq $7, %rax
    testq %rax, %rax
    jz .Lskip_scalar

.Lscalar_loop:
    vmovsd -8(%r9), %xmm1
    vmovsd (%r9), %xmm2
    vmovsd 8(%r9), %xmm3
    vmovsd (%r7), %xmm4
    vmovsd (%r14), %xmm5
    vaddsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm5, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    addq $8, %r9
    addq $8, %r7
    addq $8, %r14
    addq $8, %rdx
    decq %rax
    jnz .Lscalar_loop

.Lskip_scalar:
    # Advance to next row
    addq %rbx, %r10
    addq %rbx, %r11
    decq %r8
    jnz .Lrow_loop

    # Swap src and dst for next sweep
    xchgq %rsi, %rdi

    decq %r13
    jnz .Lsweep_loop

    # Epilogue
    addq $8, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
