    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Compute n^2
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx          # rbx = n*n

    # Compute n^2 * 8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r8           # r8 = n*n*8

    # Compute n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r9           # r9 = n*8

    # interior = n - 2
    subq    $2, %r13            # r13 = n-2

    # Load 0.125
    movsd   .LC0_125(%rip), %xmm7

.Lstep:
    decq    %r12
    jle     .Ldone

    # Pass A -> B
    movq    $1, %rax            # i = 1
.Li_AB:
    cmpq    %r13, %rax
    ja      .Li_AB_done

    movq    $1, %rcx            # j = 1
.Lj_AB:
    cmpq    %r13, %rcx
    ja      .Lj_AB_done

    # Base offset: (i*n^2 + j*n) * 8
    movq    %rax, %r10
    imulq   %r8, %r10           # r10 = i * n^2 * 8
    imulq   %r9, %rcx           # rcx = j * n * 8
    addq    %rcx, %r10          # r10 = i*n^2*8 + j*n*8

    # Initialize k offset
    movq    %r10, %r11
    addq    $8, %r11            # r11 = offset of [i][j][1]

    movq    %r13, %rax          # rax = n-2 (loop counter)
.Lk_AB_body:
    # r11 = byte offset of A[i][j][k] (same layout in B)
    movsd   (%r14, %r11), %xmm0        # center
    movsd   -8(%r14, %r11), %xmm1      # k-1
    movsd   8(%r14, %r11), %xmm2       # k+1

    # j-1
    movq    %r11, %r10
    subq    %r9, %r10
    movsd   (%r14, %r10), %xmm3

    # j+1
    movq    %r11, %r10
    addq    %r9, %r10
    movsd   (%r14, %r10), %xmm4

    # i-1
    movq    %r11, %r10
    subq    %r8, %r10
    movsd   (%r14, %r10), %xmm5

    # i+1
    movq    %r11, %r10
    addq    %r8, %r10
    movsd   (%r14, %r10), %xmm6

    # Sum of 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # Subtract 5 * center
    movsd   %xmm0, %xmm2
    paddq   %xmm2, %xmm2        # 2*center
    paddq   %xmm2, %xmm2        # 4*center
    addsd   %xmm0, %xmm2        # 5*center
    subpd   %xmm2, %xmm1

    # Multiply by 0.125
    mulsd   %xmm7, %xmm1

    # Store to B
    movsd   %xmm1, (%r15, %r11)

    # Next k
    addq    $8, %r11
    decq    %rax
    jnz     .Lk_AB_body

.Lj_AB_done:
    addq    $1, %rcx
    jmp     .Lj_AB

.Li_AB_done:
    addq    $1, %rax
    jmp     .Li_AB

    # Pass B -> A
    movq    $1, %rax            # i = 1
.Li_BA:
    cmpq    %r13, %rax
    ja      .Li_BA_done

    movq    $1, %rcx            # j = 1
.Lj_BA:
    cmpq    %r13, %rcx
    ja      .Lj_BA_done

    # Base offset: (i*n^2 + j*n) * 8
    movq    %rax, %r10
    imulq   %r8, %r10           # r10 = i * n^2 * 8
    imulq   %r9, %rcx           # rcx = j * n * 8
    addq    %rcx, %r10          # r10 = i*n^2*8 + j*n*8

    # Initialize k offset
    movq    %r10, %r11
    addq    $8, %r11            # r11 = offset of [i][j][1]

    movq    %r13, %rax          # rax = n-2 (loop counter)
.Lk_BA_body:
    # r11 = byte offset of B[i][j][k]
    movsd   (%r15, %r11), %xmm0        # center
    movsd   -8(%r15, %r11), %xmm1      # k-1
    movsd   8(%r15, %r11), %xmm2       # k+1

    # j-1
    movq    %r11, %r10
    subq    %r9, %r10
    movsd   (%r15, %r10), %xmm3

    # j+1
    movq    %r11, %r10
    addq    %r9, %r10
    movsd   (%r15, %r10), %xmm4

    # i-1
    movq    %r11, %r10
    subq    %r8, %r10
    movsd   (%r15, %r10), %xmm5

    # i+1
    movq    %r11, %r10
    addq    %r8, %r10
    movsd   (%r15, %r10), %xmm6

    # Sum of 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # Subtract 5 * center
    movsd   %xmm0, %xmm2
    paddq   %xmm2, %xmm2        # 2*center
    paddq   %xmm2, %xmm2        # 4*center
    addsd   %xmm0, %xmm2        # 5*center
    subpd   %xmm2, %xmm1

    # Multiply by 0.125
    mulsd   %xmm7, %xmm1

    # Store to A
    movsd   %xmm1, (%r14, %r11)

    # Next k
    addq    $8, %r11
    decq    %rax
    jnz     .Lk_BA_body

.Lj_BA_done:
    addq    $1, %rcx
    jmp     .Lj_BA

.Li_BA_done:
    addq    $1, %rax
    jmp     .Li_BA

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0_125:
    .value 0x3FB0000000000000
