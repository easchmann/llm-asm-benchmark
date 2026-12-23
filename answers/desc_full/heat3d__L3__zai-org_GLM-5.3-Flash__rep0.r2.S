# void heat3d(long tsteps, long n, double *A, double *B)
#
# For every interior point (1 <= i,j,k <= n-2):
#   dst = src + 0.125*((src_k[-1] - 2*src[k] + src_k[+1])
#                    + (src[j-1] - 2*src[j] + src_j[+1])
#                    + (src[i-1] - 2*src[i] + src_i[+1]))
# One sweep writes B from A, the next sweeps B back into A; boundaries fixed.
#
# GNU assembler, AT&T syntax, System V AMD64. Plain SSE2 scalar path.

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- derive loop constants -------------------------------------------
    movq    %rsi, %r12              # r12 = n
    leaq    (%rdi,%rdi), %rsi       # rsi = sweep counter = 2*tsteps
    movq    %r12, %rbp              # rbp = n-2 (interior values per axis)
    subq    $2, %rbp
    movq    %r12, %r11
    shlq    $3, %r11                # r11 = +8n     (j+1 neighbour, bytes)
    movq    %r11, %r10
    negq    %r10                    # r10 = -8n     (j-1 neighbour)
    movq    %r11, %r9
    imulq   %r12, %r9               # r9  = +8*n*n  (i+1 neighbour)
    movq    %r9, %r8
    negq    %r8                     # r8  = -8*n*n  (i-1 neighbour)

    movq    %rdx, %r13              # r13 = source base (starts as A)
    movq    %rcx, %r14              # r14 = dest base   (starts as B)

    movsd   .Lc125(%rip), %xmm0     # xmm0 low lane = 0.125

    # ---- sweep loop: alternating source/destination ----------------------
.Lsweep:
    # pointers for (i=1, j=1, k=1): base + n*n + n + 1 elements
    leaq    (%r13,%r9), %rbx        # rbx = &src[(1,1,0)]
    leaq    (%rbx,%r11), %rbx
    addq    $8, %rbx                #      -> (1,1,1), element units follow
    leaq    (%r14,%r9), %rdx        # rdx = &dst[(1,1,0)]
    leaq    (%rdx,%r11), %rdx
    addq    $8, %rdx

    movq    %rbp, %rax              # i counter
.Li_loop:
    movq    %rbp, %r15              # j counter
.Lj_loop:
    movq    %rbp, %rcx              # k counter: n-2 interior values
.Lk_loop:
    # --- k-axis term: 0.125*(src[k-1] - 2*src[k] + src[k+1]) ---
    movsd   (%rbx), %xmm1           # c = src[k]
    movaps  %xmm1, %xmm2
    addsd   %xmm1, %xmm2            # 2*c
    movsd   -8(%rbx), %xmm3         # src[k-1]
    addsd   8(%rbx), %xmm3          # + src[k+1]
    subsd   %xmm2, %xmm3            # - 2c
    mulsd   %xmm0, %xmm3            # k-axis term

    # --- i-axis: 0.125*(A[i-1][j][k] - 2c + A[i+1][j][k]) ---
    movsd   (%rbx,%r8), %xmm4       # r8 = -8*n*n
    addsd   (%rbx,%r9), %xmm4       # r9 = +8*n*n
    subsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4

    # --- j-axis: 0.125*(A[i][j-1][k] - 2c + A[i][j+1][k]) ---
    movsd   (%rbx,%r10), %xmm5      # r10 = -8n
    addsd   (%rbx,%r11), %xmm5      # r11 = +8n
    subsd   %xmm2, %xmm5
    mulsd   %xmm0, %xmm5

    addsd   %xmm4, %xmm3            # k-term + i-term
    addsd   %xmm5, %xmm3            # + j-term
    addsd   %xmm1, %xmm3            # + c
    movsd   %xmm3, (%rdx)           # store (interior only)

    addq    $8, %rbx
    addq    $8, %rdx
    decq    %rcx
    jne     .Lk_loop

    # advance to next j row: after the last processed k (n-2) the pointer
    # sits at (i, j, n-1); the next row's (i, j+1, 1) is 2 doubles further.
    addq    $16, %rbx
    addq    $16, %rdx
    decq    %r15
    jne     .Lj_loop

    # next i plane: pointer at (i, n-1, 1); target (i+1, 1, 1) is 2n doubles away
    leaq    (%rbx,%r11,2), %rbx
    leaq    (%rdx,%r11,2), %rdx
    decq    %rax
    jne     .Li_loop

    xchgq   %r13, %r14              # swap roles: next sweep reads the other array
    decq    %rsi
    jne     .Lsweep

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .p2align 3
.Lc125:                             # 0.125
    .double 0.125

    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
