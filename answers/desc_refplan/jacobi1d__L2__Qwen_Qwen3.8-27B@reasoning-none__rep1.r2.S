.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 16
.Lthree:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

.section .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    leaq rdi, (rdi, rdi, 1)    # rdi = 2 * tsteps

    # Load the constant 3.0 (broadcast to 4 lanes) into ymm2
    vmovapd ymm2, .Lthree(%rip)

    # Compute loop bounds
    # r9 = n - 1 (interior loop runs while i < n-1, i.e., i <= n-2)
    movq %rsi, %r9
    decq %r9

    # r8 = 1 + ((n-2) & -4)  -- vector loop bound
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r8

    # Main loop over half-steps
    testq %rdi, %rdi
    jz .Ldone

.Louter_loop:
    # Vector part: process 4 doubles at a time, i from 1 while i < r8
    movq $1, %rax

.Lvec_loop:
    cmpq %r8, %rax
    jge .Lvec_done

    # Load three vectors:
    #   src[i-1..i+2] at (rdx + 8*(i-1)) = rdx - 8 + 8*i
    #   src[i..i+3]   at (rdx + 8*i)
    #   src[i+1..i+4] at (rdx + 8*i + 8)
    vmovupd (%rax, %rdx, 8, -8), %ymm0   # src[i-1..i+2]
    vmovupd (%rax, %rdx, 8), %ymm1       # src[i..i+3]
    vmovupd (%rax, %rdx, 8, 8), %ymm3    # src[i+1..i+4]

    # Sum the three vectors
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rax, %rcx, 8)

    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Scalar part: process remaining interior elements
    # rax is either 1 (if vector part didn't run) or r8 (if it did)
    # We need to process from rax up to but not including r9
.Lscalar_loop:
    cmpq %r9, %rax
    jge .Lscalar_done

    # dst[rax] = (src[rax-1] + src[rax] + src[rax+1]) / 3.0
    movsd -8(%rax, %rdx, 8), %xmm0   # src[i-1]
    addsd (%rax, %rdx, 8), %xmm0     # + src[i]
    addsd 8(%rax, %rdx, 8), %xmm0    # + src[i+1]
    divsd .Lthree(%rip), %xmm0       # / 3.0

    movsd %xmm0, (%rax, %rcx, 8)

    incq %rax
    jmp .Lscalar_loop

.Lscalar_done:
    # Swap source and destination pointers
    xchgq %rdx, %rcx

    # Decrement half-step counter
    decq %rdi
    jnz .Louter_loop

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
