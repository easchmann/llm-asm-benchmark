# ============================================================================
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3D heat stencil, GNU assembler, AT&T syntax, x86-64 System V.
# Index (i,j,k) lives at (i*n + j)*n + k.  For every timestep:
#   B <- f(A);  A <- f(B)
# where
#   f: P[i][j][k] = 0.25*src[i][j][k]
#      + 0.125*( src[i+1][j][k] + src[i-1][j][k]
#              + src[i][j+1][k] + src[i][j-1][k]
#              + src[i][j][k+1] + src[i][j][k-1] )
# (this is algebraically identical to the requested expression:
#  A + 0.125*(...-2A+...) three times == 0.25*A + 0.125*sum_of_neighbors,
#  since 1 - 3*2*0.125 = 0.25)
# Only 1 <= i,j,k <= n-2 are written; boundaries are untouched.
# ============================================================================

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # rbx = tsteps
    movq %rsi, %r14          # r14 = n
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = B

.Ltime_step:
    movq %r12, %rdi          # src = A
    movq %r13, %rcx          # dst = B
    call .Lstencil
    movq %r13, %rdi          # src = B
    movq %r12, %rcx          # dst = A
    call .Lstencil

    decq %rbx
    jne .Ltime_step

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ----------------------------------------------------------------------------
# .Lstencil: one full pass, both directions share identical code.
#   Inputs:  %rdi = src base pointer,  %rcx = dst base pointer,  %r14 = n
#   Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, rbp, r15, xmm/ymm regs.
#   Preserves: rbx, r12-r15 (except rbp used as scratch, saved by heat3d).
# ----------------------------------------------------------------------------
    .p2align 4
.Lstencil:
    subq $32, %rsp
    # [rsp]    = mmax   (n-2, interior points per axis)
    # [rsp+8]  = scalar tail iterations per k-row
    # [rsp+16] = vector (4-wide) iterations per k-row

    vbroadcastsd .Lone_quarter(%rip), %ymm14   # 0.25
    vbroadcastsd .Lone_eighth(%rip),  %ymm15   # 0.125

    movq %r14, %r9               # r9 = n
    movq %r9, %r10
    shlq $3, %r10                # r10 = row stride bytes   (n*8)
    movq %r10, %r8
    negq %r8                     # r8 = -row stride
    movq %r10, %r11
    imulq %r9, %r11              # r11 = plane stride bytes (n*n*8)
    movq %r11, %r15
    negq %r15                    # r15 = -plane stride

    leaq -2(%r9), %rax           # rax = n - 2
    movq %rax, (%rsp)            # mmax

    cmpq $6, %r9
    jl .Lno_vector
    leaq -6(%r9), %r9            # vectors cover k = 1 .. 4*vc, need 4*vc <= n-2
    shrq $2, %r9
    incq %r9                     # vc = ((n-6)/4) + 1 == floor((n-2)/4)
    movq %r9, 16(%rsp)
    shlq $2, %r9                 # 4*vc
    subq %r9, %rax               # tail = (n-2) - 4*vc
    jmp .Lhave_counts
.Lno_vector:
    movq $0, 16(%rsp)            # vc = 0
.Lhave_counts:
    movq %rax, 8(%rsp)           # tail count
    movq (%rsp), %rax            # rax = i counter

    leaq (%rdi,%r11), %rsi
    leaq (%rsi,%r10), %rsi       # rsi = &src[1][1][0]
    leaq (%rcx,%r11), %rdx
    leaq (%rdx,%r10), %rdx       # rdx = &dst[1][1][0]

    .p2align 4
.Li_loop:
    movq (%rsp), %rbp            # rbp = j counter
    .p2align 4
.Lj_loop:
    addq $8, %rsi                # move to interior start k = 1
    addq $8, %rdx

    movq 16(%rsp), %r9           # vector iteration count
    testq %r9, %r9
    je .Lscalar_only
    .p2align 4
.Lk_vector:
    vmulpd (%rsi), %ymm14, %ymm0            # 0.25 * c
    vmovupd -8(%rsi), %ymm1                 # A[i][j][k-1]
    vaddpd 8(%rsi), %ymm1, %ymm1            # + A[i][j][k+1]
    vmovupd (%rsi,%r8), %ymm2               # A[i][j-1][k]
    vaddpd (%rsi,%r10), %ymm2, %ymm2        # + A[i][j+1][k]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%rsi,%r15), %ymm2              # A[i-1][j][k]
    vaddpd (%rsi,%r11), %ymm2, %ymm2        # + A[i+1][j][k]
    vaddpd %ymm2, %ymm1, %ymm1              # sum of six neighbours
    vmulpd %ymm15, %ymm1, %ymm1             # * 0.125
    vaddpd %ymm1, %ymm0, %ymm0              # 0.25*c + 0.125*sum
    vmovupd %ymm0, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    decq %r9
    jne .Lk_vector

.Lscalar_only:
    movq 8(%rsp), %r9            # scalar tail iteration count
    testq %r9, %r9
    je .Lrow_done
    .p2align 4
.Lk_scalar:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0             # 0.25 * c
    vmovsd -8(%rsi), %xmm1
    vaddsd 8(%rsi), %xmm1, %xmm1            # + k-1 / k+1 neighbours
    vmovsd (%rsi,%r8), %xmm2
    vaddsd (%rsi,%r10), %xmm2, %xmm2        # + j-1 / j+1 neighbours
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%rsi,%r15), %xmm2
    vaddsd (%rsi,%r11), %xmm2, %xmm2        # + i-1 / i+1 neighbours
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1             # * 0.125
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jne .Lk_scalar

.Lrow_done:
    addq $8, %rsi                # step to beginning (k=0) of row j+1
    addq $8, %rdx
    decq %rbp
    jne .Lj_loop

    # after j-loop: rsi = &src[i][n-1][0]; skip two more rows to reach
    # &src[i+1][1][0] (row n-1 is boundary, row 0 of next plane is boundary)
    leaq (%rsi,%r10), %rsi
    leaq (%rsi,%r10), %rsi
    leaq (%rdx,%r10), %rdx
    leaq (%rdx,%r10), %rdx
    decq %rax
    jne .Li_loop

    addq $32, %rsp
    vzeroupper
    ret

    .section .rodata
    .p2align 5
.Lone_quarter:
    .quad 0x3fd0000000000000     # 0.25 = 2^-2
.Lone_eighth:
    .quad 0x3fc0000000000000     # 0.125 = 2^-3  (fixed: was 0x3fe... = 0.5)
