    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Load 0.2 constant, broadcast to ymm15
    vmovsd  .Lfpoint2(%rip), %xmm0
    vpermilpd $0, %xmm0, %xmm0          # duplicate to both doubles in xmm
    vinsertf128 $1, %xmm0, %ymm0, %ymm15 # fill all 4 doubles

    # Outer time loop: rbx = t
    xorq    %rbx, %rbx
    jmp     .Ltime_check

.Ltime_body:
    # ==================== Sweep 1: A -> B ====================
    movq    $1, %r8                         # r8 = i
    jmp     .Ls1_i_check

.Ls1_i_body:
    movq    %r8, %r9                        # r9 = i*n (row offset in elements)
    imulq   %r13, %r9
    leaq    (%r9, %r13), %r10               # r10 = (i+1)*n
    subq    %r13, %r9                       # r9  = (i-1)*n  (after adding i+1)

    # Restore correct row offsets: we incremented then decremented; fix:
    # Actually let's recalculate properly
    movq    %r8, %r10
    imulq   %r13, %r10                      # r10 = i*n
    leaq    (%r10, %r13), %r11              # r11 = (i+1)*n
    movq    %r10, %rax
    subq    %r13, %rax                      # rax = (i-1)*n

    # Inner j loop for sweep 1
    movq    $1, %rcx                        # rcx = j
    movq    %r13, %rdi
    subq    $2, %rdi                        # rdi = n-2
    jmp     .Ls1_j_check

.Ls1_j_body:
    # Compute element offsets
    leaq    (%r10, %rcx), %rsi              # rsi = i*n + j (center)
    leaq    (%rax, %rcx), %rdx              # rdx = (i-1)*n + j (up)
    leaq    (%r11, %rcx), %rbp              # rbp = (i+1)*n + j (down)

    # Load 5 values from A
    vmovsd  (%r14, %rsi, 8), %xmm1          # A[i][j]
    vmovsd  -8(%r14, %rsi, 8), %xmm2        # A[i][j-1]
    vmovsd  8(%r14, %rsi, 8), %xmm3         # A[i][j+1]
    vmovsd  (%r14, %rdx, 8), %xmm4          # A[i-1][j]
    vmovsd  (%r14, %rbp, 8), %xmm5          # A[i+1][j]

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1            # multiply by 0.2

    vmovsd  %xmm1, (%r15, %rsi, 8)          # B[i*n+j] = result

    addq    $1, %rcx
.Ls1_j_check:
    cmpq    %rdi, %rcx
    jb      .Ls1_j_body

    addq    $1, %r8
.Ls1_i_check:
    movq    %r13, %rdi
    subq    $1, %rdi
    cmpq    %rdi, %r8
    jb      .Ls1_i_body

    # ==================== Sweep 2: B -> A ====================
    movq    $1, %r8                         # r8 = i
    jmp     .Ls2_i_check

.Ls2_i_body:
    movq    %r8, %r10
    imulq   %r13, %r10                      # r10 = i*n
    leaq    (%r10, %r13), %r11              # r11 = (i+1)*n
    movq    %r10, %rax
    subq    %r13, %rax                      # rax = (i-1)*n

    movq    $1, %rcx                        # rcx = j
    movq    %r13, %rdi
    subq    $2, %rdi                        # rdi = n-2
    jmp     .Ls2_j_check

.Ls2_j_body:
    leaq    (%r10, %rcx), %rsi              # rsi = i*n + j
    leaq    (%rax, %rcx), %rdx              # rdx = (i-1)*n + j
    leaq    (%r11, %rcx), %rbp              # rbp = (i+1)*n + j

    vmovsd  (%r15, %rsi, 8), %xmm1
    vmovsd  -8(%r15, %rsi, 8), %xmm2
    vmovsd  8(%r15, %rsi, 8), %xmm3
    vmovsd  (%r15, %rdx, 8), %xmm4
    vmovsd  (%r15, %rbp, 8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1

    vmovsd  %xmm1, (%r14, %rsi, 8)          # A[i*n+j] = result

    addq    $1, %rcx
.Ls2_j_check:
    cmpq    %rdi, %rcx
    jb      .Ls2_j_body

    addq    $1, %r8
.Ls2_i_check:
    movq    %r13, %rdi
    subq    $1, %rdi
    cmpq    %rdi, %r8
    jb      .Ls2_i_body

    addq    $1, %rbx
.Ltime_check:
    cmpq    %r12, %rbx
    jb      .Ltime_body

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lfpoint2:
    .quad 0x3fc999999999999a    # 0.2 as double

