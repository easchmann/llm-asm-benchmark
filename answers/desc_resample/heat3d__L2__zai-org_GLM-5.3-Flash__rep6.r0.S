# heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Runs tsteps iterations; each iteration performs:
#   B_interior = A_interior + 0.125*(Di+Dj+Dk of A)
#   A_interior = B_interior + 0.125*(Di+Dj+Dk of B)
# Interior: 1 <= i,j,k <= n-2. Boundaries of both arrays are never written.
#
# Vectorized over the k (fastest) axis with 4-lane AVX (ymm) chunks,
# scalar cleanup for the remainder. Only AVX (no AVX-512, no FMA).

    .section .rodata
    .align 8
.LC125:
    .double 0.125

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdx, %rbx            # A
    movq  %rcx, %rbp            # B
    movq  %rsi, %r12            # n
    movq  %rdi, %r13            # tsteps

.Ltstep:
    # pass 1: A -> B
    movq  %rbx, %rdi
    movq  %rbp, %rsi
    movq  %r12, %rcx
    call  .Lpass
    # pass 2: B -> A
    movq  %rbp, %rdi
    movq  %rbx, %rsi
    movq  %r12, %rcx
    call  .Lpass

    decq  %r13
    jnz   .Ltstep

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
.Lsize_heat3d_end:

# ----------------------------------------------------------------------------
# .Lpass: one full stencil sweep, dst_int = src_int + 0.125*(Di+Dj+Dk)
# inputs: %rdi = src base, %rsi = dst base, %rcx = n
# clobbers: rax, rcx, rdx, r8-r15, ymm0-ymm8 (callee-saved regs preserved)
# ----------------------------------------------------------------------------
.Lpass:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rcx, %r8             # r8 = n   (later: -n*8 bytes)
    movq  %rcx, %r9
    imulq %r8, %r9              # r9 = n*n (later: -n*n*8 bytes)

    movq  %r9, %r12
    shlq  $3, %r12              # r12 = n*n*8 bytes (i stride)
    movq  %r8, %r13
    shlq  $3, %r13              # r13 = n*8 bytes   (j stride)

    movq  %r8, %r14
    subq  $2, %r14              # r14 = m = n-2 (interior count per axis)

    movq  %r14, %r10
    shrq  $2, %r10              # r10 = number of full 4-element k chunks
    movq  %r14, %r11
    andq  $3, %r11              # r11 = scalar tail elements in k

    movq  %r13, %r8
    negq  %r8                   # r8 = -n*8 bytes  (j-1 offset)
    movq  %r12, %r9
    negq  %r9                   # r9 = -n*n*8 bytes (i-1 offset)

    vmovddup .LC125(%rip), %ymm8    # ymm8 = 0.125 (all lanes)

    addq  %r12, %rdi            # src row base at i=1, j=0
    addq  %r12, %rsi            # dst row base at i=1, j=0

.Li_loop:
    movq  %rdi, %rbx
    addq  %r13, %rbx            # rbx = src row (i, j=1)
    movq  %rsi, %rbp
    addq  %r13, %rbp            # rbp = dst row (i, j=1)
    movq  %r14, %r15            # j loop counter = m

.Lj_loop:
    leaq  8(%rbx), %rcx         # rcx = &src(i,j,1)   (vector chunk pointer)
    leaq  8(%rbp), %rdx         # rdx = &dst(i,j,1)
    movq  %r10, %rax
    testq %rax, %rax
    jz    .Lktail

.Lkvec:
    vmovupd (%rcx), %ymm0           # c       = A[i][j][k..k+3]
    vmovupd -8(%rcx), %ymm1         # A[..][k-1..]
    vmovupd 8(%rcx), %ymm2          # A[..][k+1..]
    vmovupd (%rcx,%r13), %ymm3      # A[i][j+1][k..]
    vmovupd (%rcx,%r8),  %ymm4      # A[i][j-1][k..]
    vmovupd (%rcx,%r12), %ymm5      # A[i+1][j][k..]
    vmovupd (%rcx,%r9),  %ymm6      # A[i-1][j][k..]

    vaddpd %ymm0, %ymm0, %ymm7      # 2c
    vaddpd %ymm1, %ymm2, %ymm1      # cw + ce
    vsubpd %ymm7, %ymm1, %ymm1      # Di
    vaddpd %ymm3, %ymm4, %ymm3      # cn + cs
    vsubpd %ymm7, %ymm3, %ymm3      # Dj
    vaddpd %ymm5, %ymm6, %ymm5      # cd + cu
    vsubpd %ymm7, %ymm5, %ymm5      # Dk

    vaddpd %ymm3, %ymm1, %ymm1      # Di + Dj
    vaddpd %ymm5, %ymm1, %ymm1      # Di + Dj + Dk
    vmulpd %ymm8, %ymm1, %ymm1      # 0.125 * laplacian
    vaddpd %ymm0, %ymm1, %ymm1      # c + 0.125 * laplacian
    vmovupd %ymm1, (%rdx)

    addq  $32, %rcx
    addq  $32, %rdx
    decq  %rax
    jnz   .Lkvec

.Lktail:
    movq  %r11, %rax
    testq %rax, %rax
    jz    .Lkdone

.Lkscal:
    vmovsd (%rcx), %xmm0            # c
    vaddsd %xmm0, %xmm0, %xmm4      # 2c
    vmovsd -8(%rcx), %xmm1          # cw
    vaddsd 8(%rcx), %xmm1, %xmm1    # cw + ce
    vsubsd %xmm4, %xmm1, %xmm1      # Di
    vmovsd (%rcx,%r13), %xmm2       # cs
    vaddsd (%rcx,%r8),  %xmm2, %xmm2
    vsubsd %xmm4, %xmm2, %xmm2      # Dj
    vmovsd (%rcx,%r12), %xmm3       # cu
    vaddsd (%rcx,%r9),  %xmm3, %xmm3
    vsubsd %xmm4, %xmm3, %xmm3      # Dk

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1      # Di + Dj + Dk
    vmulsd %xmm8, %xmm1, %xmm1      # 0.125 * laplacian
    vaddsd %xmm0, %xmm1, %xmm1      # c + 0.125 * laplacian
    vmovsd %xmm1, (%rdx)

    addq  $8, %rcx
    addq  $8, %rdx
    decq  %rax
    jnz   .Lkscal

.Lkdone:
    addq  %r13, %rbx                # next j
    addq  %r13, %rbp
    decq  %r15
    jnz   .Lj_loop

    addq  %r12, %rdi                # next i
    addq  %r12, %rsi
    decq  %r14
    jnz   .Li_loop

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

.Lfunc_end:
    .size heat3d, .Lfunc_end - heat3d
