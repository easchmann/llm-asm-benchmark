.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-steps = 2 * tsteps
    shlq    $1, %rdi

    # Broadcast 0.2 into ymm15
    vmovapd const_0_2(%rip), %ymm15

    # Precompute n-1 (for scalar loop bound) in r13
    movq    %rsi, %r13
    decq    %r13                # r13 = n-1

    # Precompute vector loop end column: rax = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # align down to multiple of 4
    addq    $1, %rax            # 1 + ((n-2) & -4)

.Lhalf_step:
    # Set up row pointers for first interior row (i=1)
    # Source matrix in rdx, destination in rcx
    # Row stride = 8 * n, using rsi (n) as index with scale 8
    movq    %rdx, %rbx          # rbx = source row 0 (i-1)
    leaq    (%rdx,%rsi,8), %r10 # r10 = source row 1 (i)
    leaq    (%r10,%rsi,8), %r12 # r12 = source row 2 (i+1)
    leaq    (%rcx,%rsi,8), %r11 # r11 = destination row 1 (i)

    # Row counter: number of interior rows = n-2
    movq    %rsi, %r8
    subq    $2, %r8             # r8 = n-2

.Lrow_loop:
    # Vectorized column loop: j from 1 to rax-1, step 4
    movq    $1, %r9             # r9 = column index j

.Lvec_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_loop

    # Load center, left, right, up, down
    vmovupd (%r10,%r9,8), %ymm0         # center
    vmovupd -8(%r10,%r9,8), %ymm1       # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1        # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1         # up (row i-1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1         # down (row i+1)
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to destination
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar column loop: while j < n-1 (r13)
    cmpq    %r13, %r9
    jge     .Lrow_done

    vmovsd  (%r10,%r9,8), %xmm0         # center
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0 # left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0  # right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0   # up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0   # down
    vmulsd  %xmm15, %xmm0, %xmm0         # multiply by 0.2 (low 64 bits of ymm15)
    vmovsd  %xmm0, (%r11,%r9,8)          # store

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_done:
    # Advance all row pointers by one row (8 * n bytes)
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    decq    %r8
    jnz     .Lrow_loop

    # Swap source and destination for next half-step
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .Lhalf_step

    # Epilogue
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
