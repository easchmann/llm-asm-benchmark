    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .section .rodata
.Lone_third:
    .long 0x3FC5555555555555  # 1/3 in double precision

    .section .text
jacobi1d:
    # System V calling convention:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)

    # Save callee-saved registers we'll use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11

    mov    %rdi, %r12      # r12 = tsteps
    mov    %rsi, %r13      # r13 = n
    mov    %rdx, %r14      # r14 = A
    mov    %rcx, %r15      # r15 = B

    # Number of interior points: i from 1 to n-2 inclusive
    # That's (n-2) points, so we loop while i < n-1
    # Let's use a counter for the number of interior points
    # i goes from 1 to n-2, so count = n - 2

    # Set up pointers for the interior start
    # A[1] is at A + 8
    # B[1] is at B + 8

    lea    8(%r14), %rax    # rax = &A[1]
    lea    8(%r15), %rbx    # rbx = &B[1]

    # Count of interior points
    lea    -2(%r13), %rcx   # rcx = n - 2 (number of interior points)

    # Outer loop over tsteps
.Louter_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # For i=1: A[0], A[1], A[2] -> B[1]
    # For i=k: A[k-1], A[k], A[k+1] -> B[k]
    #
    # Using pointers:
    # A[i-1] is at (rax - 8) when i=1, i.e., A[0]
    # A[i] is at rax when i=1
    # A[i+1] is at (rax + 8) when i=1
    #
    # After each iteration, advance rax and rbx by 8

    mov    %rcx, %r11       # r11 = counter for phase 1

    test   %r11, %r11
    jle    .Lphase1_done

.Lphase1_loop:
    # Load A[i-1], A[i], A[i+1]
    movsd  -8(%rax), %xmm0   # A[i-1]
    movsd  0(%rax), %xmm1    # A[i]
    movsd  8(%rax), %xmm2    # A[i+1]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    # Divide by 3
    movsd  .Lone_third(%rip), %xmm3
    mulsd  %xmm3, %xmm0

    # Store to B[i]
    movsd  %xmm0, 0(%rbx)

    # Advance pointers
    add    $8, %rax
    add    $8, %rbx
    dec    %r11
    jne    .Lphase1_loop
.Lphase1_done:

    # Now rax points past A[n-2] (i.e., &A[n-1]), rbx points past B[n-2] (i.e., &B[n-1])
    # We need to go back to the start for phase 2
    # But wait, we need B[i-1], B[i], B[i+1] for i=1..n-2
    # B[0] is at B, which is (rbx - 8*(n-2) - 8) ... this is getting complicated
    # Let me reset pointers

    lea    8(%r14), %rax    # rax = &A[1]
    lea    8(%r15), %rbx    # rbx = &B[1]

    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    mov    %rcx, %r11       # r11 = counter for phase 2

    test   %r11, %r11
    jle    .Lphase2_done

.Lphase2_loop:
    # Load B[i-1], B[i], B[i+1]
    movsd  -8(%rbx), %xmm0   # B[i-1]
    movsd  0(%rbx), %xmm1    # B[i]
    movsd  8(%rbx), %xmm2    # B[i+1]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    # Divide by 3
    movsd  .Lone_third(%rip), %xmm3
    mulsd  %xmm3, %xmm0

    # Store to A[i]
    movsd  %xmm0, 0(%rax)

    # Advance pointers
    add    $8, %rax
    add    $8, %rbx
    dec    %r11
    jne    .Lphase2_loop
.Lphase2_done:

    # Decrement tsteps
    dec    %r12
    jne    .Louter_loop

    # Restore registers
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size jacobi1d, .-jacobi1d
