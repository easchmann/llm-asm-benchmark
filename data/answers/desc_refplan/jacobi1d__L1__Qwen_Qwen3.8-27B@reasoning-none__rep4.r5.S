    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
jacobi1d:
    # System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # All registers used are caller-saved.

    # half-steps = 2 * tsteps
    leaq    (%rdi,%rdi), %rdi

    # r11 = n
    movq    %rsi, %r11

    # r12 = n - 1 (scalar upper bound, exclusive: i < n-1)
    leaq    -1(%r11), %r12

    # Vector loop upper bound: r8 = 1 + ((n-2) & -4)
    leaq    -2(%r11), %r8    # r8 = n - 2
    andq    $-4, %r8         # r8 = (n-2) & -4
    addq    $1, %r8          # r8 = 1 + ((n-2) & -4) = vec_end

    # Load 3.0 into ymm2 (broadcast to all 4 lanes)
    vmovsd  .Lthree(%rip), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    # If no half-steps, jump to done
    testq   %rdi, %rdi
    jz      .Ldone

    # rdx = source, rcx = destination
    # rdi = half-step counter
    # r12 = n - 1 (scalar upper bound, exclusive)
    # r8 = vec_end (vector upper bound, exclusive)

.Louter:
    # i = 1
    movl    $1, %eax

    # Vector loop: while (i < r8)
    cmpq    %r8, %rax
    jge     .Lscalar

.Lvec_loop:
    # Compute 8*i in r10
    movq    %rax, %r10
    shlq    $3, %r10            # r10 = 8 * i

    # Load three 256-bit chunks
    # src[i-1..i+2]: rdx + 8*(i-1) = rdx + 8*i - 8
    # src[i..i+3]:   rdx + 8*i
    # src[i+1..i+4]: rdx + 8*i + 8
    vmovupd -8(%rdx,%r10), %ymm0
    vmovupd (%rdx,%r10), %ymm1
    vmovupd 8(%rdx,%r10), %ymm3

    # Sum all three
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Divide by 3
    vdivpd  %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%r10)

    # i += 4
    addl    $4, %eax

    # Loop if i < r8
    cmpq    %r8, %rax
    jl      .Lvec_loop

    # Scalar loop: i from current to n-2 (i < r12 where r12 = n-1)
.Lscalar:
    # rax = i
    cmpq    %r12, %rax
    jge     .Lhalf_done

.Lscalar_loop:
    # i in rax
    movq    %rax, %r10
    shlq    $3, %r10            # r10 = 8 * i

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
    vmovsd  -8(%rdx,%r10), %xmm0
    vmovsd  (%rdx,%r10), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0    # src[i-1] + src[i]
    vmovsd  8(%rdx,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # + src[i+1]

    # Divide by 3.0
    vdivsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx,%r10)

    addl    $1, %eax
    cmpq    %r12, %rax
    jl      .Lscalar_loop

.Lhalf_done:
    # Swap source and destination
    xchgq   %rdx, %rcx

    # Decrement half-step counter
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
