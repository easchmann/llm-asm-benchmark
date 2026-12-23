# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Computes the 3D 7-point heat stencil, two half-steps per time step
# (A -> B, then B -> A), for tsteps full time steps.  Only interior
# elements (1 <= i,j,k <= n-2) are written; boundaries are left fixed.
#
# Register usage:
#   rdi = 2*tsteps half-step counter
#   rsi = n (pointer computations, loop bounds)
#   rdx / rcx = source / destination base, swapped every half-step
#   r15 = 8*n*n (bytes per i-plane, preserved across all loops)
#   r11 = 1 + ((n-2) & -4), end of the vectorized part over k
#   r8 = i, r9 = j, r10 = k
#   For each (i,j): rax = src line (i,j,0), r14 = dst line (i,j,0),
#     rbx = src line (i-1,j,0), rbp = (i+1,j,0),
#     r12 = (i,j-1,0), r13 = (i,j+1,0)
#   ymm15 = 0.125 broadcast; ymm0-ymm4 temporaries
#
# Element (i,j,k) is at byte offset 8*((i*n + j)*n + k).

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    add     %rdi, %rdi                  # rdi = 2*tsteps half-steps

    mov     %rsi, %r15
    imul    %rsi, %r15                  # n*n
    shl     $3, %r15                    # r15 = 8*n*n (bytes per i-plane)

    lea     -2(%rsi), %r11              # n-2
    and     $-4, %r11                   # (n-2) & -4  (vector elements)
    inc     %r11                        # r11 = 1 + ((n-2) & -4)

    vmovupd .LC0(%rip), %ymm15          # ymm15 = 0.125 (4 doubles)

.Lhalf:
    mov     $1, %r8                     # i = 1
.Li_loop:
    mov     $1, %r9                     # j = 1
.Lj_loop:
    # ---- compute the six line pointers for (i, j) ----
    mov     %r8, %r10
    imul    %rsi, %r10                  # i*n
    add     %r9, %r10                   # i*n + j
    imul    %rsi, %r10                  # (i*n + j)*n
    shl     $3, %r10                    # byte offset of line (i,j,0)
    lea     (%rdx,%r10), %rax           # src centre line
    lea     (%rcx,%r10), %r14           # dst centre line
    mov     %rax, %rbx
    sub     %r15, %rbx                  # src line i-1
    lea     (%rax,%r15), %rbp           # src line i+1
    lea     (,%rsi,8), %r10             # 8*n
    mov     %rax, %r12
    sub     %r10, %r12                  # src line j-1
    lea     (%rax,%r10), %r13           # src line j+1

    # ---- vector part over k: k = 1, 5, ... while k < r11 ----
    mov     $1, %r10
    cmp     %r11, %r10
    jae     .Lscalar
    .p2align 4
.Lvec:
    vmovupd (%rax,%r10,8), %ymm0        # c
    vaddpd  %ymm0, %ymm0, %ymm1         # 2c
    vmovupd (%rbp,%r10,8), %ymm2        # A[i+1][j][k..k+3]
    vsubpd  %ymm1, %ymm2, %ymm2         # - 2c
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2 # + A[i-1][j][k..k+3]   -> d_i
    vmulpd  %ymm15, %ymm2, %ymm2        # 0.125 * d_i
    vmovupd (%r13,%r10,8), %ymm3        # A[i][j+1][k..k+3]
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3 # + A[i][j-1][k..k+3]   -> d_j
    vmulpd  %ymm15, %ymm3, %ymm3        # 0.125 * d_j
    vmovupd 8(%rax,%r10,8), %ymm4       # A[i][j][k+1..k+4]
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4 # + A[i][j][k-1..k+2] -> d_k
    vmulpd  %ymm15, %ymm4, %ymm4        # 0.125 * d_k
    vaddpd  %ymm2, %ymm0, %ymm0         # c + 0.125*d_i
    vaddpd  %ymm3, %ymm0, %ymm0         # + 0.125*d_j
    vaddpd  %ymm4, %ymm0, %ymm0         # + 0.125*d_k
    vmovupd %ymm0, (%r14,%r10,8)
    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lvec

    # ---- scalar tail over k: descending from n-2 down to r11 ----
.Lscalar:
    lea     -2(%rsi), %r10              # k = n-2
    cmp     %r11, %r10
    jb      .Lkend                      # no scalar elements (r11 > n-2)
    .p2align 4
.Lscl:
    vmovsd  (%rax,%r10,8), %xmm0        # c
    vaddsd  %xmm0, %xmm0, %xmm1         # 2c
    vmovsd  (%rbp,%r10,8), %xmm2        # A[i+1][j][k]
    vsubsd  %xmm1, %xmm2, %xmm2         # - 2c
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2 # + A[i-1][j][k]        -> d_i
    vmulsd  %xmm15, %xmm2, %xmm2        # 0.125 * d_i
    vmovsd  (%r13,%r10,8), %xmm3        # A[i][j+1][k]
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3 # + A[i][j-1][k]        -> d_j
    vmulsd  %xmm15, %xmm3, %xmm3        # 0.125 * d_j
    vmovsd  8(%rax,%r10,8), %xmm4       # A[i][j][k+1]
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4 # + A[i][j][k-1]      -> d_k
    vmulsd  %xmm15, %xmm4, %xmm4        # 0.125 * d_k
    vaddsd  %xmm2, %xmm0, %xmm0         # c + 0.125*d_i
    vaddsd  %xmm3, %xmm0, %xmm0         # + 0.125*d_j
    vaddsd  %xmm4, %xmm0, %xmm0         # + 0.125*d_k
    vmovsd  %xmm0, (%r14,%r10,8)
    sub     $1, %r10
    cmp     %r11, %r10
    jae     .Lscl
.Lkend:
    # ---- next j (continue while j <= n-2) ----
    inc     %r9
    lea     -1(%rsi), %rax              # n-1 (rax is dead here)
    cmp     %rax, %r9
    jb      .Lj_loop
    # ---- next i (continue while i <= n-2) ----
    inc     %r8
    lea     -1(%rsi), %rax              # n-1 (rax is dead here)
    cmp     %rax, %r8
    jb      .Li_loop

    # ---- half-step done: swap source and destination ----
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align  32
.LC0:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
