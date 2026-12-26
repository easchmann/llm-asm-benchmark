    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.LC_0125:
    .quad 0x3FC0000000000000   # 0.125
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # rbp = 8*n (bytes per j-row)
    movq    %rsi, %rbp
    shlq    $3, %rbp

    # r12 = n-1
    movq    %rsi, %r12
    decq    %r12

    # r14 = 2*tsteps (half-steps)
    movq    %rdi, %r14
    shlq    $1, %r14

    # Load 0.125 broadcast into ymm15
    vvmovapd .LC_0125(%rip), %ymm15

.Lhalfstep:
    testq   %r14, %r14
    jz      .Ldone

    # rdx = source, rcx = destination
    movq    $1, %r8              # i = 1
.Li_loop:
    cmpq    %r12, %r8
    jge     .Lnext_half

    movq    $1, %r9              # j = 1
.Lj_loop:
    cmpq    %r12, %r9
    jge     .Lnext_i

    # Compute byte offset: (i*n + j)*n * 8
    movq    %r8, %rax
    imulq   %r15, %rax           # rax = i * 8*n*n
    movq    %r9, %rbx
    imulq   %rbp, %rbx           # rbx = j * 8*n
    addq    %rbx, %rax           # rax = total byte offset

    # Source center line base
    leaq    (%rdx, %rax), %r13   # r13 = src + (i*n+j)*n*8
    # Destination center line base
    leaq    (%rcx, %rax), %r14   # r14 = dst + (i*n+j)*n*8

    # k loop: process in blocks of 4
    movq    $1, %r10             # k = 1

    # Determine if we can do vector loads (need at least 4 elements from k=1 to k=n-2)
    # n >= 3, so n-2 >= 1. We can vectorize if n-2 >= 4, i.e., n >= 6
    movq    %rsi, %rax
    cmpq    $6, %rax
    jl      .Lscalar_only        # n < 6, skip vector part

    # Vector part: k from 1 to n-2 in steps of 4
    # r11 = end of vector part: 1 + ((n-2) & -4)
    # Actually, we want to process k = 1, 5, 9, ... as long as k+3 <= n-2
    # So the last k in vector part is: 1 + 4*(floor((n-3)/4)) = 1 + ((n-3)/4)*4
    # Let's compute: num_scalar = n-2 (elements from k=1 to k=n-2)
    # num_vector_blocks = (n-2) / 4, but we start at k=1
    # Actually, k ranges from 1 to n-2 inclusive, that's n-2 elements.
    # We can do vector blocks of 4 while we have at least 4 elements remaining.

    # Compute vector end: largest multiple of 4 >= 1 such that start+3 <= n-2
    # Let's just loop: while k <= n-5 (i.e., k+3 <= n-2), do vector load of 4
    # k from 1, 5, 9, ... while k <= n-5

    # r11 = n-5
    movq    %r12, %r11
    subq    $4, %r11             # r11 = n-5

    # If r10 (k=1) <= r11 (n-5), we can do at least one vector block
    # But we need to be careful: if n-2 < 4, no vector blocks. Already handled by n>=6 check?
    # n=6: n-2=4, so k=1 to 4, one block of 4. n-5=1, so k=1 <= 1, yes.
    # n=5: n-2=3, no vector blocks. But we already skipped for n<6.

.Lk_vec:
    cmpq    %r11, %r10
    jg      .Lk_scalar_start

    # 8*k offset
    movq    %r10, %rax
    shlq    $3, %rax             # rax = 8*k

    # Pointers for the 4 elements starting at k
    # center: r13 + rax
    # i-1: r13 + rax - r15
    # i+1: r13 + rax + r15
    # j-1: r13 + rax - rbp
    # j+1: r13 + rax + rbp

    # Load 4 doubles from center
    vmovupd (%r13, %rax), %ymm0         # ymm0 = c[0..3]

    # Load 4 doubles from i-1
    leaq    (%r13, %rax, 1, -1*%r15), %rax
    vmovupd (%rax), %ymm1               # ymm1 = c_i-1[0..3]
    
    # Wait, I need to save the base. Let me redo this more carefully.
    
.Lk_vec2:
    cmpq    %r11, %r10
    jg      .Lk_scalar_start

    # Compute base offset 8*k
    movq    %r10, %r11
    shlq    $3, %r11             # r11 = 8*k

    # Load center
    vmovupd (%r13, %r11), %ymm0    # ymm0 = A[i][j][k..k+3]

    # Load i-1: (r13 - r15) + r11
    leaq    (%r13, %r11, 1, -1*%r15), %rax
    vmovupd (%rax), %ymm1          # ymm1 = A[i-1][j][k..k+3]

    # Load i+1: (r13 + r15) + r11
    leaq    (%r13, %r11, 1, 1*%r15), %rax
    vmovupd (%rax), %ymm2          # ymm2 = A[i+1][j][k..k+3]

    # Load j-1: (r13 - rbp) + r11
    leaq    (%r13, %r11, 1, -1*%rbp), %rax
    vmovupd (%rax), %ymm3          # ymm3 = A[i][j-1][k..k+3]

    # Load j+1: (r13 + rbp) + r11
    leaq    (%r13, %r11, 1, 1*%rbp), %rax
    vmovupd (%rax), %ymm4          # ymm4 = A[i][j+1][k..k+3]

    # For k-1 and k+1, we need to shift the center array
    # k-1: elements at k-1, k, k+1, k+2 => from r13 + r11 - 8, load 4
    # k+1: elements at k+1, k+2, k+3, k+4 => from r13 + r11 + 8, load 4

    # Load k-1: (r13 + r11 - 8), 4 doubles
    leaq    (%r13, %r11), %rax
    subq    $8, %rax
    vmovupd (%rax), %ymm5          # ymm5 = A[i][j][k-1..k+2]

    # Load k+1: (r13 + r11 + 8), 4 doubles
    leaq    (%r13, %r11), %rax
    addq    $8, %rax
    vmovupd (%rax), %ymm6          # ymm6 = A[i][j][k+1..k+4]

    # Compute d_i = (i+1) - 2*c + (i-1)
    vaddpd  %ymm1, %ymm2, %ymm1    # ymm1 = (i-1) + (i+1)
    vaddpd  %ymm0, %ymm0, %ymm2    # ymm2 = 2*c
    vsubpd  %ymm2, %ymm1, %ymm1    # ymm1 = (i+1) - 2*c + (i-1)

    # Compute d_j = (j+1) - 2*c + (j-1)
    vaddpd  %ymm3, %ymm4, %ymm3    # ymm3 = (j-1) + (j+1)
    vsubpd  %ymm2, %ymm3, %ymm3    # ymm3 = (j+1) - 2*c + (j-1)

    # For d_k, we need: for each position p in 0..3,
    # d_k[p] = c[p+1] - 2*c[p] + c[p-1]
    # ymm5 = c shifted left by 1 (c[p-1] at position p)
    # ymm6 = c shifted right by 1 (c[p+1] at position p)
    # d_k = ymm6 - 2*ymm0 + ymm5

    vaddpd  %ymm5, %ymm6, %ymm5    # ymm5 = (k-1) + (k+1)
    vsubpd  %ymm2, %ymm5, %ymm5    # ymm5 = (k+1) - 2*c + (k-1)

    # Sum all three differences
    vaddpd  %ymm1, %ymm3, %ymm1    # ymm1 = d_i + d_j
    vaddpd  %ymm5, %ymm1, %ymm1    # ymm1 = d_i + d_j + d_k

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm1, %ymm1   # ymm1 = 0.125 * (sum of diffs)

    # Add to center
    vaddpd  %ymm0, %ymm1, %ymm1    # ymm1 = c + 0.125*sum

    # Store to destination
    leaq    (%r14, %r11), %rax
    vmovupd %ymm1, (%rax)

    # Advance k by 4
    addq    $4, %r10
    jmp     .Lk_vec2

.Lscalar_only:
    # Skip vector part, go to scalar
.Lk_scalar_start:
    # Scalar part: process remaining k from current r10 to n-2
    # If we did vector blocks, r10 is now at the next unprocessed k
    # If we skipped vector, r10 is still 1

.Lk_scalar:
    cmpq    %r12, %r10
    jge     .Lk_done

    # Compute 8*k
    movq    %r10, %rax
    shlq    $3, %rax             # rax = 8*k

    # Center pointer: r13 + rax
    leaq    (%r13, %rax), %r11   # r11 = &center

    # Load center
    vmovsd  (%r11), %xmm0        # xmm0 = A[i][j][k]

    # i-1: (r13 - r15) + 8*k
    leaq    (%r13, %rax), %r11
    subq    %r15, %r11
    vmovsd  (%r11), %xmm1        # xmm1 = A[i-1][j][k]

    # i+1: (r13 + r15) + 8*k
    leaq    (%r13, %rax), %r11
    addq    %r15, %r11
    vmovsd  (%r11), %xmm2        # xmm2 = A[i+1][j][k]

    # j-1: (r13 - rbp) + 8*k
    leaq    (%r13, %rax), %r11
    subq    %rbp, %r11
    vmovsd  (%r11), %xmm3        # xmm3 = A[i][j-1][k]

    # j+1: (r13 + rbp) + 8*k
    leaq    (%r13, %rax), %r11
    addq    %rbp, %r11
    vmovsd  (%r11), %xmm4        # xmm4 = A[i][j+1][k]

    # k-1: r13 + 8*k - 8
    leaq    (%r13, %rax), %r11
    subq    $8, %r11
    vmovsd  (%r11), %xmm5        # xmm5 = A[i][j][k-1]

    # k+1: r13 + 8*k + 8
    leaq    (%r13, %rax), %r11
    addq    $8, %r11
    vmovsd  (%r11), %xmm6        # xmm6 = A[i][j][k+1]

    # Sum of 6 neighbors
    vaddsd  %xmm1, %xmm2, %xmm1  # (i-1) + (i+1)
    vaddsd  %xmm3, %xmm4, %xmm3  # (j-1) + (j+1)
    vaddsd  %xmm5, %xmm6, %xmm5  # (k-1) + (k+1)
    vaddsd  %xmm3, %xmm1, %xmm1  # (i terms) + (j terms)
    vaddsd  %xmm5, %xmm1, %xmm1  # + (k terms) => sum of 6 neighbors

    # 0.125 * sum
    vmulsd  .LC_0125(%rip), %xmm1, %xmm1

    # 0.25 * center = 2 * 0.125 * center
    vmulsd  .LC_0125(%rip), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm2, %xmm2  # 0.25 * center

    # result = 0.125*sum + 0.25*center
    vaddsd  %xmm2, %xmm1, %xmm1

    # Store to destination
    leaq    (%r14, %rax), %r11
    vmovsd  %xmm1, (%r11)

    incq    %r10
    jmp     .Lk_scalar

.Lk_done:
    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lnext_half:
    xchgq   %rdx, %rcx
    decq    %r14
    jmp     .Lhalfstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size heat3d, .-heat3d
