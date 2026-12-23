.globl jacobi2d
.type jacobi2d, @function
.text

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq  %rdi, %r15      # r15 = tsteps
    movq  %rsi, %r14      # r14 = n
    movq  %rdx, %r12      # r12 = A
    movq  %rcx, %r13      # r13 = B

    movq  %r14, %rbp
    salq  $3, %rbp        # rbp = n * 8 (row stride in bytes)

    leaq  -2(%r14), %rbx  # rbx = n - 2

    movabsq $0x3FC999999999999A, %rax
    movq    %rax, %xmm0   # xmm0 = 0.2

.tstep_loop:

    # ===== Step 1: B_interior = 0.2 * stencil(A) =====
    leaq  8(%r12), %r10              # &A[0][1]
    leaq  8(%r12, %rbp), %r11       # &A[1][1]
    leaq  8(%r12, %rbp, 2), %rax    # &A[2][1]
    leaq  8(%r13, %rbp), %rcx       # &B[1][1]

    movq  %rbx, %r8                  # row counter

.row1:
    movq  %rbx, %r9
    shrq  $1, %r9                    # (n-2)/2 vector iterations

.vec1:
    movupd  -8(%r11), %xmm1         # [A[i][j-1], A[i][j]]
    movupd   8(%r11), %xmm2         # [A[i][j+1], A[i][j+2]]
    movupd  (%r11),   %xmm3         # [A[i][j],   A[i][j+1]]
    movupd  (%rax),   %xmm4         # [A[i+1][j], A[i+1][j+1]]
    movupd  (%r10),   %xmm5         # [A[i-1][j], A[i-1][j+1]]
    addpd   %xmm3, %xmm1
    addpd   %xmm2, %xmm1
    addpd   %xmm4, %xmm1
    addpd   %xmm5, %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rcx)
    addq    $16, %r11
    addq    $16, %rax
    addq    $16, %r10
    addq    $16, %rcx
    decq    %r9
    jnz     .vec1

    testq   $1, %rbx
    jz      .row1_done
    movsd   -8(%r11), %xmm1
    addsd   (%r11), %xmm1
    addsd   8(%r11), %xmm1
    addsd   (%rax), %xmm1
    addsd   (%r10), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

.row1_done:
    addq    $16, %r10
    addq    $16, %r11
    addq    $16, %rax
    addq    $16, %rcx
    decq    %r8
    jnz     .row1

    # ===== Step 2: A_interior = 0.2 * stencil(B) =====
    leaq  8(%r13), %r10              # &B[0][1]
    leaq  8(%r13, %rbp), %r11       # &B[1][1]
    leaq  8(%r13, %rbp, 2), %rax    # &B[2][1]
    leaq  8(%r12, %rbp), %rcx       # &A[1][1]

    movq  %rbx, %r8

.row2:
    movq  %rbx, %r9
    shrq  $1, %r9

.vec2:
    movupd  -8(%r11), %xmm1
    movupd   8(%r11), %xmm2
    movupd  (%r11),   %xmm3
    movupd  (%rax),   %xmm4
    movupd  (%r10),   %xmm5
    addpd   %xmm3, %xmm1
    addpd   %xmm2, %xmm1
    addpd   %xmm4, %xmm1
    addpd   %xmm5, %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rcx)
    addq    $16, %r11
    addq    $16, %rax
    addq    $16, %r10
    addq    $16, %rcx
    decq    %r9
    jnz     .vec2

    testq   $1, %rbx
    jz      .row2_done
    movsd   -8(%r11), %xmm1
    addsd   (%r11), %xmm1
    addsd   8(%r11), %xmm1
    addsd   (%rax), %xmm1
    addsd   (%r10), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

.row2_done:
    addq    $16, %r10
    addq    $16, %r11
    addq    $16, %rax
    addq    $16, %rcx
    decq    %r8
    jnz     .row2

    decq    %r15
    jnz     .tstep_loop

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
