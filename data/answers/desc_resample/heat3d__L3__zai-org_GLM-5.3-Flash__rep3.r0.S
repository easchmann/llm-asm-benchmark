# heat3d - 3D heat stencil (PolyBench style), AVX vectorized along the k axis.
# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 8
.LC125:
    .double 0.125
.LC25:
    .double 0.25

    .text

# ---------------------------------------------------------------
# STENCIL src, dst
# dst(i,j,k) = 0.25*src(i,j,k) + 0.125*(sum of the 6 neighbours)
# for 1 <= i,j,k <= n-2.  Boundaries of dst untouched.
# Clobbers: rax, rsi, rdi, r8-r11, r14, r15, xmm0-9/ymm0-9.
# Persistents used: rbx = n, r12 = n*8 (row bytes), r13 = n*n*8 (plane bytes).
# ---------------------------------------------------------------
.macro STENCIL src, dst
    vmovsd      .LC125(%rip), %xmm8
    vbroadcastsd %xmm8, %ymm8          # ymm8 = 0.125
    vmovsd      .LC25(%rip), %xmm9
    vbroadcastsd %xmm9, %ymm9          # ymm9 = 0.25
    mov         %rbx, %r11
    dec         %r11                   # r11 = n-1  (loop limit)
    mov         $1, %rsi               # i = 1
.Li\@:
    mov         %rsi, %rax
    imul        %r12, %rax
    add         \src, %rax             # src row base for row i (j=0)
    lea         8(%rax), %r14          # r14 = &(src[i][1][0])
    mov         %rsi, %rax
    imul        %r12, %rax
    add         \dst, %rax
    add         $8, %rax
    mov         %rax, %r15             # r15 = &(dst[i][1][0])
    mov         $1, %rdi               # j = 1
.Lj\@:
    cmp         %r11, %rdi
    jae         .Ljd\@
    lea         -3(%r11), %r9          # r9 = n-4 : full-vector k limit
    mov         $1, %r10               # k = 1
.Lkv\@:                                 # ---- vector body: 4 k values ----
    cmp         %r9, %r10
    jge         .Lkt\@                 # signed cmp: r9 may be -1 when n==3
    lea         (%r14,%r10,8), %r8     # r8 = &src[i][j][k]
    vmovupd     (%r8), %ymm0           # C
    vmovupd     8(%r8), %ymm6          # k+1
    vmovupd     -8(%r8), %ymm7         # k-1
    vmovupd     (%r8,%r13), %ymm2      # j+1
    vmovupd     (%r8,%r12), %ymm4      # i+1
    mov         %r8, %rax
    sub         %r13, %rax
    vmovupd     (%rax), %ymm3          # j-1
    add         %r13, %rax
    sub         %r12, %rax
    vmovupd     (%rax), %ymm5          # i-1
    vaddpd      %ymm3, %ymm2, %ymm1    # (j+1)+(j-1)
    vaddpd      %ymm5, %ymm4, %ymm4    # (i+1)+(i-1)
    vaddpd      %ymm4, %ymm1, %ymm1
    vaddpd      %ymm7, %ymm1, %ymm1    # + (k-1)
    vaddpd      %ymm6, %ymm1, %ymm1    # + (k+1)  -> neighbour sum
    vmulpd      %ymm8, %ymm1, %ymm1    # sum * 0.125
    vmulpd      %ymm9, %ymm0, %ymm0    # C * 0.25
    vaddpd      %ymm1, %ymm0, %ymm0    # result
    vmovupd     %ymm0, (%r15,%r10,8)
    add         $4, %r10
    jmp         .Lkv\@
.Lkt\@:                                 # ---- scalar tail ----
    cmp         %r11, %r10
    jae         .Lkd\@
    lea         (%r14,%r10,8), %r8
    vmovsd      (%r8), %xmm0
    vmovsd      8(%r8), %xmm6
    vmovsd      -8(%r8), %xmm7
    vmovsd      (%r8,%r13), %xmm2
    vmovsd      (%r8,%r12), %xmm4
    mov         %r8, %rax
    sub         %r13, %rax
    vmovsd      (%rax), %xmm3
    add         %r13, %rax
    sub         %r12, %rax
    vmovsd      (%rax), %xmm5
    vaddsd      %xmm3, %xmm2, %xmm1
    vaddsd      %xmm5, %xmm4, %xmm4
    vaddsd      %xmm4, %xmm1, %xmm1
    vaddsd      %xmm7, %xmm1, %xmm1
    vaddsd      %xmm6, %xmm1, %xmm1
    vmulsd      %xmm8, %xmm1, %xmm1
    vmulsd      %xmm9, %xmm0, %xmm0
    vaddsd      %xmm1, %xmm0, %xmm0
    vmovsd      %xmm0, (%r15,%r10,8)
    inc         %r10
    jmp         .Lkt\@
.Lkd\@:
    add         $8, %r14               # next j
    add         $8, %r15
    inc         %rdi
    jmp         .Lj\@
.Ljd\@:
    inc         %rsi
    cmp         %r11, %rsi
    jb          .Li\@
.endm

# ---------------------------------------------------------------
heat3d:
    push        %rbx
    push        %rbp
    push        %r12
    push        %r13
    push        %r14
    push        %r15

    mov         %rsi, %rbx             # rbx = n
    mov         %rsi, %r12
    shl         $3, %r12               # r12 = n*8        (row stride, bytes)
    mov         %r12, %r13
    imul        %rsi, %r13             # r13 = n*n*8      (plane stride, bytes)
    mov         %rdi, %rbp             # rbp = tsteps

.Ltstep:
    STENCIL     %rdx, %rcx             # B <- stencil(A)
    STENCIL     %rcx, %rdx             # A <- stencil(B)
    dec         %rbp
    jnz         .Ltstep

    vzeroupper
    pop         %r15
    pop         %r14
    pop         %r13
    pop         %r12
    pop         %rbp
    pop         %rbx
    ret

    .size   heat3d, .-heat3d
