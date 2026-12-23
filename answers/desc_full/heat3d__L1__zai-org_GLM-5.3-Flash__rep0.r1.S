# heat3d - 3D heat equation stencil, AVX vectorized
# void heat3d(long tsteps, long n, double *A, double *B)
#
# B[i][j][k] = A[i][j][k]
#            + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#            + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#            + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
# then the same update A <- f(B), repeated tsteps times.
# Only the diagonal kernel (no FMA needed): computed expression-by-expression.

    .text
    .globl  heat3d
    .type   heat3d, @function

# ---- one full stencil sweep: reads src, writes dst (same expression order) ----
    .macro STENCIL src, dst
    movq    %r12, %rax
    imulq   %r13, %rax                  # rax = n * rowbytes = 8*n^2 (plane stride)

    leaq    (\src, %rax, 1), %rdi       # start of row (i=1, j=0)
    addq    %r12, %rdi                  # rdi = center row (1,1)
    leaq    (\dst, %rax, 1), %rsi
    addq    %r12, %rsi                  # rsi = matching destination row
    movq    %rdi, %r10
    subq    %r12, %r10                  # r10 = row (i, j-1)
    leaq    (%rdi, %r12, 1), %r11       # r11 = row (i, j+1)
    movq    %rdi, %r8
    subq    %rax, %r8                   # r8  = row (i-1, j)
    leaq    (%rdi, %rax, 1), %r9        # r9  = row (i+1, j)

    movq    %r13, %rdx
    subq    $2, %rdx                    # i loop count = n-2
.Li_\@:
    movq    %r13, %rcx
    subq    $2, %rcx                    # j loop count = n-2
.Lj_\@:
    movq    $8, %rax                    # byte offset of first interior element (k=1)
    jmp     2f
.Lv_\@:
    vmovupd (%rdi, %rax, 1), %ymm0      # center
    vaddpd  %ymm0, %ymm0, %ymm1         # 2*A[i][j][k]
    vmovupd (%r9,  %rax, 1), %ymm2      # A[i+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,  %rax, 1), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2        # 0.125*(...)
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r11, %rax, 1), %ymm2      # A[j+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10, %rax, 1), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 8(%rdi, %rax, 1), %ymm2     # A[k+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rdi, %rax, 1), %ymm2, %ymm2   # + A[k-1]
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rax, 1)
    addq    $32, %rax
2:  cmpq    %rbp, %rax
    jle     .Lv_\@

    # ---- overlapped tail chunk (covers up to 3 remaining elements) ----
    # all loads stay inside the array; the store is lane-masked so that
    # boundary elements are never written.
    vmovupd (%rdi, %rax, 1), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1
    vmovupd (%r9,  %rax, 1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,  %rax, 1), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r11, %rax, 1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10, %rax, 1), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 8(%rdi, %rax, 1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rdi, %rax, 1), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm13, (%rsi, %rax, 1)

    # advance all six row pointers by one row (8*n bytes)
    addq    %r12, %rdi
    addq    %r12, %rsi
    addq    %r12, %r8
    addq    %r12, %r9
    addq    %r12, %r10
    addq    %r12, %r11
    decq    %rcx
    jne     .Lj_\@

    # next i row block: skip the two boundary rows (j=0 and j=n-1)
    leaq    (%rdi, %r12, 2), %rdi
    leaq    (%rsi, %r12, 2), %rsi
    leaq    (%r8,  %r12, 2), %r8
    leaq    (%r9,  %r12, 2), %r9
    leaq    (%r10, %r12, 2), %r10
    leaq    (%r11, %r12, 2), %r11
    decq    %rdx
    jne     .Li_\@
    .endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx                  # tsteps
    movq    %rsi, %r13                  # n
    movq    %rdx, %r14                  # A
    movq    %rcx, %r15                  # B

    movq    %r13, %r12                  # r12 = rowbytes = 8*n
    shlq    $3, %r12

    leaq    -40(%r12), %rbp             # last full-chunk limit: offset <= 8n-40,
                                        # chunk offsets k0..k0+3 all interior
    vmovupd .Lc125(%rip), %ymm14        # 0.125 broadcast

    # tail store mask: lane L all-ones iff L < rem, rem = (n-2) & 3
    movl    %r13d, %eax
    subl    $2, %eax
    andl    $3, %eax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0
    vmovdqu .Lcnt(%rip), %ymm1          # lane values 0,1,2,3
    vpcmpgtq %ymm1, %ymm0, %ymm13       # ymm13[L] = (rem > L)

.Lstep:
    STENCIL %r14, %r15                  # B[i][j][k] <- f(A)
    STENCIL %r15, %r14                  # A[i][j][k] <- f(B)
    decq    %rbx
    jne     .Lstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %r13
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
.Lc125:     .double 0.125, 0.125, 0.125, 0.125
.Lcnt:      .quad   0, 1, 2, 3
