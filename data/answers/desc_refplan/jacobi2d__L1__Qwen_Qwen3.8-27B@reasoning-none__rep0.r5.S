    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # On entry: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Set up half-step count: rdi = 2 * tsteps
    salq    $1, %rdi                # rdi = 2 * tsteps

    # Save n in r13
    movq    %rsi, %r13              # r13 = n

    # Row stride in rbx (8 * n bytes)
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %rbx              # rbx = 8 * n

    # Loop bounds
    movq    %r13, %r12
    decq    %r12                    # r12 = n - 1 (row loop bound: i < n-1)

    # Load 0.2 into ymm15 (all four lanes) and xmm15
    vmovupd .LC0(%rip), %ymm15

.Lhalf_loop:
    testq   %rdi, %rdi
    je      .Ldone

    # Initialize row pointers for i = 1
    # Source matrix in rdx, destination in rcx
    leaq    (%rdx,%rbx), %r10       # src row 1 (current interior row)
    movq    %rdx, %r8               # src row 0 (row above)
    leaq    (%rdx,%rbx,2), %r9      # src row 2 (row below)
    leaq    (%rcx,%rbx), %r11       # dst row 1

    movq    $1, %r14                # r14 = i = 1

.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Lhalf_done

    # --- Vector part: process 4 doubles at a time starting at j = 1 ---
    # We can vectorize as long as j + 4 <= n - 1, i.e., j <= n - 5
    # So the vector loop runs while j < n - 4
    leaq    -4(%r13), %rax          # rax = n - 4

    movq    $1, %r15                # r15 = j = 1

.Lvector_loop:
    cmpq    %rax, %r15
    jge     .Lscalar_part

    leaq    (%r15,8), %rax          # rax = 8 * j

    # Load the five 256-bit vectors
    vmovupd -8(%r10,%rax), %ymm0    # A[i][j-1 .. j+2]
    vmovupd (%r10,%rax), %ymm1      # A[i][j .. j+3]
    vmovupd 8(%r10,%rax), %ymm2     # A[i][j+1 .. j+4]
    vmovupd (%r8,%rax), %ymm3       # A[i-1][j .. j+3]
    vmovupd (%r9,%rax), %ymm4       # A[i+1][j .. j+3]

    # Sum in order: centre + left + right + below + above
    vaddpd  %ymm0, %ymm1, %ymm1     # left + centre
    vaddpd  %ymm2, %ymm1, %ymm1     # + right
    vaddpd  %ymm3, %ymm1, %ymm1     # + above
    vaddpd  %ymm4, %ymm1, %ymm1     # + below

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm1, %ymm1

    # Store to destination
    vmovupd %ymm1, (%r11,%rax)

    addq    $4, %r15
    jmp     .Lvector_loop

.Lscalar_part:
    # Scalar part: process remaining columns from j = r15 to n - 2
    cmpq    %r12, %r15
    jge     .Lrow_end

.Lscalar_loop:
    leaq    (%r15,8), %rax

    movsd   -8(%r10,%rax), %xmm0
    movsd   (%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2
    movsd   (%r8,%rax), %xmm3
    movsd   (%r9,%rax), %xmm4

    # Sum in order: centre + left + right + above + below
    addsd   %xmm0, %xmm1            # left + centre
    addsd   %xmm2, %xmm1            # + right
    addsd   %xmm3, %xmm1            # + above
    addsd   %xmm4, %xmm1            # + below

    # Multiply by 0.2
    mulsd   .LC1(%rip), %xmm1

    # Store
    movsd   %xmm1, (%r11,%rax)

    addq    $1, %r15
    cmpq    %r12, %r15
    jl      .Lscalar_loop

.Lrow_end:
    # Advance to next row
    addq    %rbx, %r10
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r11
    addq    $1, %r14

    cmpq    %r12, %r14
    jl      .Lrow_loop

.Lhalf_done:
    # Swap source and destination
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalf_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
    .align 8
.LC1:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
