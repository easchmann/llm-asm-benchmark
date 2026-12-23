    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $3, %rsi
    jl      .Lexit
    testq   %rdi, %rdi
    jle     .Lexit

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %rbx          # n
    leaq    (,%rbx,8), %r12     # s1 = 8*n
    movq    %rbx, %rax
    imulq   %rbx, %rax
    leaq    (,%rax,8), %r9      # s2 = 8*n*n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

.Lts_loop:
    movq    %r13, %rdi
    movq    %r14, %rsi
    call    .Lpass
    movq    %r14, %rdi
    movq    %r13, %rsi
    call    .Lpass
    decq    %r15
    jnz     .Lts_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --------------------------------------------------------------------
# .Lpass(src=rdi, dst=rsi)
#
# Preserves: rbx, r9, r12, r13, r14, r15 across this call.
# Clobbers: rax, rcx, rdx, r8, r10, r11 and xmm regs.
#
# Concrete register plan (using only caller-saved + stack spills as needed):
#   r8  : i
#   r10 : j-dependent base for dst current i   (= dst + i*s2 + j*s1)
#   r11 : j-dependent base for src current i   (= src + i*s2 + j*s1)
#   rax,rcx,rdx : scratch (i-1/i+1 row bases, k-loop bounds)
#
# We re-derive i-1 and i+1 pointer bases per (i,j) using
#   (i±1)*s2 + j*s1 = (i*s2 + j*s1) ± s2
# which we already have as . +- r9.
#
# Inner-loop vectorization along k (2 doubles per SSE2 register).
# k from 1 to n-2, so (n-2) points; handle odd tail scalar.
# --------------------------------------------------------------------

.Lpass:
    movq    $1, %r8                     # i

.Li_loop:
    movq    %rbx, %rax
    decq    %rax                        # rax = n-1
    cmpq    %rax, %r8
    jge     .Ldone                      # i from 1 to n-2

    # Base offset for (i,*,*):
    movq    %r8, %rcx
    imulq   %r9, %rcx                   # rcx = i*s2

    # r11 = &src[i][0][0]
    leaq    (%rdi,%rcx), %r11
    # r10 = &dst[i][0][0]
    leaq    (%rsi,%rcx), %r10

    movq    $1, %rdx                    # j = 1

.Lj_loop:
    movq    %rbx, %rax
    decq    %rax                        # n-1
    cmpq    %rax, %rdx
    jge     .Li_next                    # j: 1..n-2

    # Row base offsets within current i-plane: j * s1
    movq    %rdx, %rax
    imulq   %r12, %rax                  # rax = j*s1

    # Pointers to (i, j, 0) in src/dst
    leaq    (%r11,%rax), %rcx           # rcx = &src[i][j][0]
    leaq    (%r10,%rax), %rax           # rax = &dst[i][j][0]

    # Neighbor row pointers in src (for i-1 and i+1 at same j):
    #   src[i-1][j][0] = &src[i][j][0] - s2
    #   src[i+1][j][0] = &src[i][j][0] + s2
    # For j±1 at same i:
    #   src[i][j-1][0] = &src[i][j][0] - s1
    #   src[i][j+1][0] = &src[i][j][0] + s1

    # Prepare pointers:
    leaq    -336(%rsp,%rcx), %rsp     # dummy
