    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    addq    %rdi, %rdi                    # rdi = 2 * tsteps  (half-step counter)

    vbroadcastsd .LC0(%rip), %ymm15       # ymm15 = 0.2 in all four lanes

    leaq    -1(%rsi), %r13                # r13 = n - 1  (row/col loop bound)
    leaq    -2(%rsi), %rax                # rax = n - 2
    andq    $-4, %rax                     # rax = (n - 2) & -4
    addq    $1, %rax                      # rax = 1 + ((n-2) & -4)  (vector end)
    shlq    $3, %rsi                      # rsi = 8 * n  (row stride in bytes)

# ---- one half-step: dst[1..n-2][1..n-2] = 0.2 * stencil(src) ----
.Lhalfstep:
    leaq    (%rdx,%rsi), %r10             # r10 = src row i   (row 1)
    movq    %rdx, %rbx                    # rbx = src row i-1 (row 0)
    leaq    (%r10,%rsi), %r12             # r12 = src row i+1 (row 2)
    leaq    (%rcx,%rsi), %r11             # r11 = dst row i   (row 1)
    movl    $1, %r8d                      # r8  = i = 1

.Lrow:
    cmpq    %r13, %r8                     # while (i < n - 1)
    jge     .Lrows_done

    movl    $1, %r9d                      # r9 = j = 1

# ---- vector part: four columns at a time ----
.Lvec:
    cmpq    %rax, %r9                     # while (j < 1 + ((n-2) & -4))
    jge     .Lscalar
    vmovupd (%r10,%r9,8), %ymm0           # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0  # + left
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0  # + right
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0    # + up
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0    # + down
    vmulpd  %ymm15, %ymm0, %ymm0          # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lvec

# ---- scalar part: remaining columns of the row ----
.Lscalar:
    cmpq    %r13, %r9                     # while (j < n - 1)
    jge     .Lnext_row
    vmovsd  (%r10,%r9,8), %xmm0           # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0  # + left
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0  # + right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0    # + up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0    # + down
    vmulsd  %xmm15, %xmm0, %xmm0          # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    jmp     .Lscalar

.Lnext_row:
    addq    %rsi, %r10                    # advance all four row pointers
    addq    %rsi, %rbx                    #   by one row (8 * n bytes)
    addq    %rsi, %r12
    addq    %rsi, %r11
    addq    $1, %r8
    jmp     .Lrow

.Lrows_done:
    xchgq   %rdx, %rcx                    # swap source and destination
    subq    $1, %rdi                      # one half-step done
    jne     .Lhalfstep

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
