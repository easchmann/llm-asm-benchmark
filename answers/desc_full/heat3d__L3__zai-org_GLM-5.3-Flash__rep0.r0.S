# void heat3d(long tsteps, long n, double *A, double *B)
#
# Stack-m-layout: element (i,j,k) is at (i*n + j)*n + k.
# For every interior point: dest = A + 0.125*(second difference along i)
#                                 + 0.125*(second difference along j)
#                                 + 0.125*(second difference along k)
# One sweep writes B from A, the next sweep writes A from B; boundaries fixed.
#
# GNU assembler, AT&T syntax, System V AMD64. Uses AVX (256-bit) only.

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
    movq    %rsi, %rbp              # rbp = n-2  (number of interior values per axis)
    subq    $2, %rbp
    movq    %r12, %r11
    shlq    $3, %r11                # r11 = +8n    (j-direction byte stride)
    movq    %r11, %r10
    negq    %r10                    # r10 = -8n    (j-1 neighbour)
    movq    %r11, %r9
    imulq   %r12, %r9               # r9  = +8*n*n (i+1 neighbour)
    movq    %r9, %r8
    negq    %r8                     # r8  = -8*n*n (i-1 neighbour)

    movq    %rdx, %r13              # r13 = source base (starts as A)
    movq    %rcx, %r14              # r14 = dest base   (starts as B)

    vmovddup .Lc125(%rip), %xmm0    # xmm0 = 0.125 in all lanes

    # ---- sweep loop: alternating source/destination ----------------------
.Lsweep:
    # pointers for (i=1, j=1, k=1): base + n*n + n + 1 elements
    leaq    (%r13,%r9), %rbx        # rbx = source center pointer  (&src[(1,1,1)])
    leaq    8(%rbx,%r11), %rbx
    leaq    (%r14,%r9), %rdx        # rdx = dest center pointer    (&dst[(1,1,1)])
    leaq    8(%rdx,%r11), %rdx

    movq    %rbp, %rax              # i counter
.Li_loop:
    movq    %rbp, %r15              # j counter
.Lj_loop:
    # ---- vector part: 4 k-values at a time (AVX, unaligned OK) -----------
    movq    %rbp, %rcx
    shrq    $2, %rcx                # number of full 4-element groups
    je      .Ltail_prep
.Lvec:
    vmovupd (%rbx), %xmm2          # a0
    vaddpd  %xmm2, %xmm2, %xmm3    # 2*a0
    vmovupd -8(%rbx), %xmm4        # A[i][j][k-1]
    vsubpd  %xmm3, %xmm4, %xmm5    # km1 - 2*a0
    vmovupd 8(%rbx), %xmm6         # A[i][j][k+1]
    vaddpd  %xmm6, %xmm5, %xmm5
    vmulpd  %xmm0, %xmm5, %xmm5    # k-axis term  = 0.125*(km1 - 2a0 + kp1)

    vmovupd (%rbx,%r8), %xmm4      # A[i-1][j][k]
    vsubpd  %xmm3, %xmm4, %xmm6
    vmovupd (%rbx,%r9), %xmm7      # A[i+1][j][k]
    vaddpd  %xmm7, %xmm6, %xmm6
    vmulpd  %xmm0, %xmm6, %xmm6    # i-axis term

    vmovupd (%rbx,%r10), %xmm4     # A[i][j-1][k]
    vsubpd  %xmm3, %xmm4, %xmm7
    vmovupd (%rbx,%r11), %xmm8     # A[i][j+1][k]
    vaddpd  %xmm8, %xmm7, %xmm7
    vmulpd  %xmm0, %xmm7, %xmm7    # j-axis term

    vaddpd  %xmm7, %xmm6, %xmm9    # iterm + jterm
    vaddpd  %xmm5, %xmm9, %xmm9    # + kterm
    vaddpd  %xmm2, %xmm9, %xmm9    # + a0
    vmovupd %xmm9, (%rdx)          # store (interior lanes only ever reached)

    addq    $32, %rbx
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvec

.Ltail_prep:
    movq    %rbp, %rcx
    andq    $3, %rcx                # remaining scalar elements (0..3)
    je      .Lrow_end

    # ---- scalar tail ------------------------------------------------------
.Ltail:
    vmovsd  (%rbx), %xmm2
    vaddsd  %xmm2, %xmm2, %xmm3
    vmovsd  -8(%rbx), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm5
    vmovsd  8(%rbx), %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5

    vmovsd  (%rbx,%r8), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm6
    vmovsd  (%rbx,%r9), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6

    vmovsd  (%rbx,%r10), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm7
    vmovsd  (%rbx,%r11), %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7

    vaddsd  %xmm7, %xmm6, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vaddsd  %xmm2, %xmm9, %xmm9
    vmovsd  %xmm9, (%rdx)

    addq    $8, %rbx
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail

.Lrow_end:
    # advance to next j row: after the last processed k (n-2) the pointer
    # sits at k=n-1; the next row's k=1 is 2 doubles further.
    addq    $16, %rbx
    addq    $16, %rdx
    decq    %r15
    jne     .Lj_loop

    # next i plane: pointer must move by 2n doubles (relative rows shift by n)
    leaq    (%rbx,%r11,2), %rbx
    leaq    (%rdx,%r11,2), %rdx
    decq    %rax
    jne     .Li_loop

    xchgq   %r13, %r14              # swap roles: next sweep writes the other array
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
