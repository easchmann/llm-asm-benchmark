# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Register plan:
#   rdi = tsteps, rsi = n, rdx = src (A), rcx = dst (B)  (swapped between passes)
# Kernel (macro, expanded twice per time step once for each direction):
#   rbp = i, rbx = j, r14 = n-2 (interior count),
#   r8..r12 = pointers to center / (j-1) / (j+1) / (i-1) / (i+1) elements,
#   r13 = dst write pointer, r15 = full 4-wide chunk counter
#   ymm8 = 0.25, ymm9 = 0.125  (constants set once)
# Stencil rewritten exactly:
#   dst = c + 0.125*(sum6 - 6c) = 0.25*c + 0.125*sum6

    .text
    .globl heat3d
    .type  heat3d, @function

    .macro KERNEL
    lea    -2(%rsi), %r14              # r14 = K = n-2 interior points per axis
    mov    $1, %rbp                    # i = 1
.Li\@:
    mov    $1, %rbx                    # j = 1
.Lj\@:
    # base linear element index of (i,j,0): ((i*n)+j)*n
    mov    %rsi, %rax
    imul   %rbp, %rax                  # i*n
    add    %rbx, %rax                  # i*n + j
    imul   %rsi, %rax                  # (i*n+j)*n
    lea    8(%rdx,%rax,8), %r8         # &src[i][j][1]  (center, k=1)
    lea    8(%rcx,%rax,8), %r13        # &dst[i][j][1]
    mov    %rsi, %rax
    shl    $3, %rax                    # 8*n  (byte offset for j-1 / j+1)
    mov    %r8, %r9
    sub    %rax, %r9                   # &src[i][j-1][k]
    mov    %r8, %r10
    add    %rax, %r10                  # &src[i][j+1][k]
    imul   %rsi, %rax                  # 8*n*n (byte offset for i-1 / i+1)
    mov    %r8, %r11
    sub    %rax, %r11                  # &src[i-1][j][k]
    mov    %r8, %r12
    add    %rax, %r12                  # &src[i+1][j][k]

    mov    %r14, %r15                  # number of full 4-wide chunks
    shr    $2, %r15

    .p2align 4
.Lv\@:
    vmovupd (%r8),  %ymm0              # center      c, c+1, c+2, c+3
    vmovupd -8(%r8), %ymm1             # k-1
    vmovupd 8(%r8),  %ymm2             # k+1
    vmovupd (%r9),  %ymm3              # j-1
    vmovupd (%r10), %ymm4              # j+1
    vmovupd (%r11), %ymm5              # i-1
    vmovupd (%r12), %ymm6              # i+1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1        # 4 of the 6 neighbors
    vaddpd  %ymm5, %ymm1, %ymm1        # sum of all 6 neighbors
    vmulpd  %ymm9, %ymm1, %ymm1        # * 0.125
    vmulpd  %ymm8, %ymm0, %ymm0        # center * 0.25
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    add    $32, %r8
    add    $32, %r9
    add    $32, %r10
    add    $32, %r11
    add    $32, %r12
    add    $32, %r13
    dec    %r15
    jnz    .Lv\@

    # scalar tail: (n-2) & 3 remaining interior k values
    mov    %r14, %rax
    and    $3, %rax
    jz     .Lkd\@
.Ls\@:
    vmovsd -8(%r8), %xmm1              # k-1
    vaddsd 8(%r8), %xmm1, %xmm1        # k+1
    vaddsd (%r9), %xmm1, %xmm1         # j-1
    vaddsd (%r10), %xmm1, %xmm1        # j+1
    vaddsd (%r11), %xmm1, %xmm1        # i-1
    vaddsd (%r12), %xmm1, %xmm1        # sum of 6 neighbors
    vmulsd .Lc125(%rip), %xmm1, %xmm1  # * 0.125
    vmovsd (%r8), %xmm0                # center
    vmulsd .Lc025(%rip), %xmm0, %xmm0  # * 0.25
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13)
    add    $8, %r8
    add    $8, %r9
    add    $8, %r10
    add    $8, %r11
    add    $8, %r12
    add    $8, %r13
    dec    %rax
    jnz    .Ls\@
.Lkd\@:
    inc    %rbx
    cmp    %r14, %rbx
    jbe    .Lj\@
    inc    %rbp
    cmp    %r14, %rbp
    jbe    .Li\@
    .endm

    .p2align 4
heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    vbroadcastsd .Lc025(%rip), %ymm8   # 0.25
    vbroadcastsd .Lc125(%rip), %ymm9   # 0.125

.Lstep:
    KERNEL                             # B[i][j][k] <- f(A)
    xchg   %rdx, %rcx
    KERNEL                             # A[i][j][k] <- f(B)  (uses updated B)
    xchg   %rdx, %rcx

    dec    %rdi
    jnz    .Lstep

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 5
.Lc025:
    .double 0.25
.Lc125:
    .double 0.125
