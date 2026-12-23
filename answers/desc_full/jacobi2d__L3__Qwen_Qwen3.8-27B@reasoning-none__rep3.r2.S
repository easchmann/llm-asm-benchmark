# x86-64 System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save the original A and B pointers
    # rdx = A, rcx = B
    # We'll use:
    #   r14 = ptrA (current source for first pass)
    #   r15 = ptrB (current destination for first pass)
    movq    %rdx, %r14
    movq    %rcx, %r15

    # rdi = tsteps
    # rsi = n

    # Load 0.2 as a double
    movsd   .LC0(%rip), %xmm0

    # Main loop over tsteps
    movq    %rdi, %r13  # r13 = tsteps remaining

.tsteps_loop:
    testq   %r13, %r13
    je      .tsteps_done

    # --- Pass 1: src = r14, dst = r15 ---
    # Compute dst[i][j] = 0.2*(src[i][j]+src[i-1][j]+src[i+1][j]+src[i][j-1]+src[i][j+1])
    # for i in [1, n-2], j in [1, n-2]

    # Outer loop: i from 1 to n-2
    movq    $1, %r12          # i = 1
    movq    %rsi, %r11        # r11 = n
    leaq    -2(%rsi), %r10    # r10 = n-2 (last valid interior index)

.i_loop_p1:
    cmpq    %r12, %r10
    ja      .i_loop_p1_done

    # Precompute row base offsets for src and dst
    # r14 = src, r15 = dst
    # We need rows: i-1, i, i+1 for src; i for dst
    # Compute i * n * 8 in r8
    movq    %r12, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8           # r8 = i * n * 8

    # n * 8 in rbx
    movq    %rsi, %rbx
    shlq    $3, %rbx          # rbx = n * 8

    # Row pointers:
    leaq    0(%r14, %r8, 1), %rcx     # rcx = src + i*n*8   (row i)
    leaq    0(%r14, %r8, 1), %r9
    subq    %rbx, %r9                 # r9 = src + (i-1)*n*8
    leaq    0(%r14, %r8, 1), %r11
    addq    %rbx, %r11                # r11 = src + (i+1)*n*8
    leaq    0(%r15, %r8, 1), %rdx      # rdx = dst + i*n*8

    # Inner loop over j from 1 to n-2
    movq    $1, %r8           # j = 1 (reuse r8)

.j_loop_p1:
    cmpq    %r8, %r10
    ja      .j_loop_p1_done

    # Compute j*8 in rbx
    movq    %r8, %rbx
    shlq    $3, %rbx          # rbx = j * 8

    # Load the five values:
    # src[i-1][j] at r9 + rbx
    # src[i][j-1] at rcx + rbx - 8
    # src[i][j]   at rcx + rbx
    # src[i][j+1] at rcx + rbx + 8
    # src[i+1][j] at r11 + rbx

    movsd   0(%r9, %rbx, 1),   %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rbx, 1), %xmm2   # src[i][j-1]
    movsd   0(%rcx, %rbx, 1),  %xmm3   # src[i][j]
    movsd   8(%rcx, %rbx, 1),  %xmm4   # src[i][j+1]
    movsd   0(%r11, %rbx, 1),  %xmm5   # src[i+1][j]

    # Sum them
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to dst[i][j] = rdx + rbx
    movsd   %xmm1, 0(%rdx, %rbx, 1)

    # Increment j
    incq    %r8
    jmp     .j_loop_p1

.j_loop_p1_done:
    # End of inner loop for pass 1
    incq    %r12
    jmp     .i_loop_p1

.i_loop_p1_done:
    # --- Pass 2: src = r15, dst = r14 ---
    movq    $1, %r12          # i = 1
    leaq    -2(%rsi), %r10    # r10 = n-2

.i_loop_p2:
    cmpq    %r12, %r10
    ja      .i_loop_p2_done

    # Precompute row base offsets
    movq    %r12, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8           # r8 = i * n * 8

    movq    %rsi, %rbx
    shlq    $3, %rbx          # rbx = n * 8

    leaq    0(%r15, %r8, 1), %rcx     # rcx = src + i*n*8
    leaq    0(%r15, %r8, 1), %r9
    subq    %rbx, %r9                 # r9 = src + (i-1)*n*8
    leaq    0(%r15, %r8, 1), %r11
    addq    %rbx, %r11                # r11 = src + (i+1)*n*8
    leaq    0(%r14, %r8, 1), %rdx      # rdx = dst + i*n*8

    movq    $1, %r8           # j = 1

.j_loop_p2:
    cmpq    %r8, %r10
    ja      .j_loop_p2_done

    movq    %r8, %rbx
    shlq    $3, %rbx          # rbx = j * 8

    movsd   0(%r9, %rbx, 1),   %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rbx, 1), %xmm2   # src[i][j-1]
    movsd   0(%rcx, %rbx, 1),  %xmm3   # src[i][j]
    movsd   8(%rcx, %rbx, 1),  %xmm4   # src[i][j+1]
    movsd   0(%r11, %rbx, 1),  %xmm5   # src[i+1][j]

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, 0(%rdx, %rbx, 1)

    incq    %r8
    jmp     .j_loop_p2

.j_loop_p2_done:
    incq    %r12
    jmp     .i_loop_p2

.i_loop_p2_done:
    # Decrement tsteps
    decq    %r13
    jmp     .tsteps_loop

.tsteps_done:
    # Restore registers and return
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.LC0:
    .value 0x3FCCCCCCCCCCCCCC, 8   # 0.2 as IEEE 754 double

    .section .note.GNU-stack,"",@progbits
