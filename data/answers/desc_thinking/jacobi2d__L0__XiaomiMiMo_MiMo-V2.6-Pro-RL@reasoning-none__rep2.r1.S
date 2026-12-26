    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # tsteps loop counter
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    cmpq    $1, %rbx
    jl      .Ldone
    cmpq    $3, %r13
    jl      .Ldone

    # rbp = n * 8 (row stride in bytes)
    movq    %r13, %rbp
    shlq    $3, %rbp

    # xmm0 = 0.2 (double scalar)
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, %xmm0

.Ltime_loop:

    # ---------- A -> B ----------
    movq    $1, %r8             # i = 1
.Li_a2b:
    movq    %r8, %rax
    incq    %rax
    cmpq    %r13, %rax
    jge     .Li_a2b_done

    movq    %r8, %r10
    imulq   %rbp, %r10           # r10 = i * n * 8  (row i byte offset)

    movq    $1, %r12             # j = 1
.Lj_a2b:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r12
    jg      .Lj_a2b_done

    # rsi = byte offset of (i,j) from A: i*rbp + j*8
    leaq    (%r10, %r12, 8), %rsi

    # load 5 doubles and sum
    #   center:  A[i*n+j]
    #   left:    A[i*n+j-1]
    #   right:   A[i*n+j+1]
    #   up:      A[(i+1)*n+j]  -> offset rsi + rbp
    #   down:    A[(i-1)*n+j]  -> offset rsi - rbp

    movsd   (%r14, %rsi), %xmm1       # center
    addsd   -8(%r14, %rsi), %xmm1     # left
    addsd   8(%r14, %rsi), %xmm1      # right

    # (i+1,j): use rdx as scratch since we cannot use single LEA with scaled base add with rbp easily
    leaq    (%rsi, %rbp), %rdx        # rdx = rsi + rbp
    addsd   (%r14, %rdx), %xmm1       # up

    # (i-1,j): offset rsi - rbp
    # subtract via sub
    # Reuse rdx
    movq    %rsi, %rdx
    subq    %rbp, %rdx
    addsd   (%r14, %rdx), %xmm1       # down

    mulsd   %xmm0, %xmm1              # * 0.2

    # store to B[i*n + j]  (same byte offset)
    movsd   %xmm1, (%r15, %rsi)

    incq    %r12
    jmp     .Lj_a2b

.Lj_a2b_done:
    incq    %r8
    jmp     .Li_a2b

.Li_a2b_done:

    # ---------- B -> A ----------
    movq    $1, %r8                  # i = 1
.Li_b2a:
    movq    %r8, %rax
    incq    %rax
    cmpq    %r13, %rax
    jge     .Li_b2a_done

    movq    %r8, %r10
    imulq   %rbp, %r10               # r10 = i * n * 8

    movq    $1, %r12                 # j = 1
.Lj_b2a:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r12
    jg      .Lj_b2a_done

    leaq    (%r10, %r12, 8), %rsi    # byte offset (i,j)

    movsd   (%r15, %rsi), %xmm1
    addsd   -8(%r15, %rsi), %xmm1
    addsd   8(%r15, %rsi), %xmm1

    leaq    (%rsi, %rbp), %rdx
    addsd   (%r15, %rdx), %xmm1

    movq    %rsi, %rdx
    subq    %rbp, %rdx
    addsd   (%r15, %rdx), %xmm1

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r14, %rsi)      # store to A[i*n+j]

    incq    %r12
    jmp     .Lj_b2a

.Lj_b2a_done:
    incq    %r8
    jmp     .Li_b2a

.Li_b2a_done:

    # decrement tsteps
    decq    %rbx
    jnz     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
