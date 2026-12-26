# heat3d: 3D heat equation, alternating updates between A and B
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Arguments (System V ABI):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .file   "heat3d.S"
    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    # Early return if n < 3 or tsteps < 1
    cmpq    $3, %r12
    jl      .Ldone
    cmpq    $1, %r15
    jl      .Ldone

    # Precompute strides
    # n2 = n*n (elements)
    movq    %r12, %rax
    imulq   %r12, %rax          # rax = n*n
    movq    %rax, %r11          # r11 = n*n

    # limit = n - 2
    leaq    -2(%r12), %r9       # r9 = n - 2

    # Load 0.125 into xmm7
    movsd   .LC0, %xmm7         # xmm7 = 0.125
    # 0.875 = 1 - 0.125
    movsd   .LC1, %xmm8         # xmm8 = 0.875

    # Time step loop
.Ltime_loop:
    cmpq    $0, %r15
    je      .Ldone
    decq    %r15

    # --- Pass 1: B = f(A) ---
    # src = A (r13), dst = B (r14)
    movq    $1, %rax            # i = 1
.Li_loop_pass1:
    cmpq    %r9, %rax
    je      .Lpass1_done
    movq    $1, %rcx            # j = 1
.Lj_loop_pass1:
    cmpq    %r9, %rcx
    je      .Li_next_pass1

    # Compute base offset in elements: (i*n + j)*n + 1
    movq    %r12, %rdx
    imulq   %rax, %rdx          # rdx = i*n
    addq    %rcx, %rdx          # rdx = i*n + j
    imulq   %r12, %rdx          # rdx = (i*n+j)*n
    leaq    1(%rdx), %rdx       # rdx = (i*n+j)*n + 1

    # k loop
    movq    $1, %r8             # k = 1
.Lk_loop_pass1:
    cmpq    %r9, %r8
    je      .Lj_next_pass1

    # Element index = (i*n+j)*n + k
    # rdx = (i*n+j)*n + 1, so index = rdx + (k-1)
    leaq    -1(%r8), %rax
    addq    %rdx, %rax          # rax = element index
    imulq   $8, %rax            # rax = byte offset

    leaq    (%r13,%rax), %rcx   # rcx = &A[i][j][k] (source)
    leaq    (%r14,%rax), %rdx   # rdx = &B[i][j][k] (destination)

    # Load center and neighbors
    movsd   (%rcx), %xmm0       # center

    # i neighbors: offset = n*n*8 bytes
    movq    %r11, %rax
    imulq   $8, %rax            # rax = i_stride_bytes
    movsd   (%rcx,%rax), %xmm1  # ip = A[i+1][j][k]
    leaq    -(%rcx,%rax), %rax  # rax = &A[i-1][j][k]
    movsd   (%rax), %xmm2       # im = A[i-1][j][k]

    # j neighbors: offset = n*8 bytes
    movq    %r12, %rax
    imulq   $8, %rax            # rax = j_stride_bytes
    movsd   (%rcx,%rax), %xmm3  # jp = A[i][j+1][k]
    leaq    -(%rcx,%rax), %rax  # rax = &A[i][j-1][k]
    movsd   (%rax), %xmm4       # jm = A[i][j-1][k]

    # k neighbors: offset = 8 bytes
    leaq    8(%rcx), %rax
    movsd   (%rax), %xmm5       # kp = A[i][j][k+1]
    leaq    -8(%rcx), %rax
    movsd   (%rax), %xmm6       # km = A[i][j][k-1]

    # Compute result = 0.125*(ip+im+jp+jm+kp+km) + 0.875*center
    # sum_neighbors = ip + im + jp + jm + kp + km
    addsd   %xmm1, %xmm2        # xmm2 = ip + im
    addsd   %xmm3, %xmm4        # xmm4 = jp + jm
    addsd   %xmm5, %xmm6        # xmm6 = kp + km
    addsd   %xmm2, %xmm4        # xmm4 = ip+im+jp+jm
    addsd   %xmm6, %xmm4        # xmm4 = sum_neighbors

    # 0.125 * sum_neighbors
    mulsd   %xmm7, %xmm4        # xmm4 = 0.125 * sum_neighbors

    # 0.875 * center
    mulsd   %xmm8, %xmm0        # xmm0 = 0.875 * center

    # result
    addsd   %xmm0, %xmm4        # xmm4 = result

    # Store to B
    movsd   %xmm4, (%rdx)

    # Next k
    addq    $1, %r8
    jmp     .Lk_loop_pass1

.Lj_next_pass1:
    addq    $1, %rcx
    jmp     .Lj_loop_pass1
.Li_next_pass1:
    addq    $1, %rax
    jmp     .Li_loop_pass1

.Lpass1_done:
    # --- Pass 2: A = f(B) ---
    # src = B (r14), dst = A (r13)
    movq    $1, %rax            # i = 1
.Li_loop_pass2:
    cmpq    %r9, %rax
    je      .Ltime_loop
    movq    $1, %rcx            # j = 1
.Lj_loop_pass2:
    cmpq    %r9, %rcx
    je      .Li_next_pass2

    # Compute base offset in elements: (i*n + j)*n + 1
    movq    %r12, %rdx
    imulq   %rax, %rdx          # rdx = i*n
    addq    %rcx, %rdx          # rdx = i*n + j
    imulq   %r12, %rdx          # rdx = (i*n+j)*n
    leaq    1(%rdx), %rdx       # rdx = (i*n+j)*n + 1

    # k loop
    movq    $1, %r8             # k = 1
.Lk_loop_pass2:
    cmpq    %r9, %r8
    je      .Lj_next_pass2

    # Element index = (i*n+j)*n + k
    leaq    -1(%r8), %rax
    addq    %rdx, %rax          # rax = element index
    imulq   $8, %rax            # rax = byte offset

    leaq    (%r14,%rax), %rcx   # rcx = &B[i][j][k] (source)
    leaq    (%r13,%rax), %rdx   # rdx = &A[i][j][k] (destination)

    # Load center and neighbors
    movsd   (%rcx), %xmm0       # center

    # i neighbors: offset = n*n*8 bytes
    movq    %r11, %rax
    imulq   $8, %rax            # rax = i_stride_bytes
    movsd   (%rcx,%rax), %xmm1  # ip = B[i+1][j][k]
    leaq    -(%rcx,%rax), %rax  # rax = &B[i-1][j][k]
    movsd   (%rax), %xmm2       # im = B[i-1][j][k]

    # j neighbors: offset = n*8 bytes
    movq    %r12, %rax
    imulq   $8, %rax            # rax = j_stride_bytes
    movsd   (%rcx,%rax), %xmm3  # jp = B[i][j+1][k]
    leaq    -(%rcx,%rax), %rax  # rax = &B[i][j-1][k]
    movsd   (%rax), %xmm4       # jm = B[i][j-1][k]

    # k neighbors: offset = 8 bytes
    leaq    8(%rcx), %rax
    movsd   (%rax), %xmm5       # kp = B[i][j][k+1]
    leaq    -8(%rcx), %rax
    movsd   (%rax), %xmm6       # km = B[i][j][k-1]

    # Compute result = 0.125*(ip+im+jp+jm+kp+km) + 0.875*center
    addsd   %xmm1, %xmm2        # xmm2 = ip + im
    addsd   %xmm3, %xmm4        # xmm4 = jp + jm
    addsd   %xmm5, %xmm6        # xmm6 = kp + km
    addsd   %xmm2, %xmm4        # xmm4 = ip+im+jp+jm
    addsd   %xmm6, %xmm4        # xmm4 = sum_neighbors

    # 0.125 * sum_neighbors
    mulsd   %xmm7, %xmm4        # xmm4 = 0.125 * sum_neighbors

    # 0.875 * center
    mulsd   %xmm8, %xmm0        # xmm0 = 0.875 * center

    # result
    addsd   %xmm0, %xmm4        # xmm4 = result

    # Store to A
    movsd   %xmm4, (%rdx)

    # Next k
    addq    $1, %r8
    jmp     .Lk_loop_pass2

.Lj_next_pass2:
    addq    $1, %rcx
    jmp     .Lj_loop_pass2
.Li_next_pass2:
    addq    $1, %rax
    jmp     .Li_loop_pass2

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .double 0.125
.LC1:
    .double 0.875
