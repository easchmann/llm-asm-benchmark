# heat3d: 3D Jacobi stencil, PolyBench-style.
# void heat3d(long tsteps, long n, double *A, double *B)
# A/B are n x n x n, last index fastest. Interior points updated with
# B = A + 0.125*(d2_i + d2_j + d2_k). Boundary fixed. tsteps full steps,
# each split into two half-steps (A->B then B->A).

    .text
    .globl heat3d
    .type  heat3d, @function

# Register map (System V):
#   rdi = tsteps -> becomes 2*tsteps half-step counter
#   rsi = n (kept throughout), rdx = source, rcx = destination
#   r15 = 8*n*n   (bytes per i-plane)
#   r11 = 8*n     (bytes per j-row)
#   r8 = i, r9 = j, r10 = k
#   rax = src line (i,j,0), rbx = src line (i-1,j), rbp = src line (i+1,j),
#   r12 = src line (i,j-1), r13 = src line (i,j+1), r14 = dst line (i,j)
#   ymm15 = 0.125 broadcast; ymm0..ymm4 = temporaries
# Stack slots: (%rsp) = 1 + ((n-2) & -4)  (exclusive end of vector k loop)
#              8(%rsp) = n-1              (exclusive end of scalar k loop)

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp

    mov  %rsi, %r11
    shl  $3, %r11              # r11 = 8*n
    mov  %r11, %r15
    imul %rsi, %r15            # r15 = 8*n*n

    mov  %rsi, %rax
    sub  $2, %rax
    and  $-4, %rax
    inc  %rax
    mov  %rax, (%rsp)          # vector k limit
    mov  %rsi, %rax
    dec  %rax
    mov  %rax, 8(%rsp)         # n-1

    lea  .LC0(%rip), %rax
    vmovupd (%rax), %ymm15     # ymm15 = 0.125 broadcast

    lea  (%rdi,%rdi), %rdi     # half-steps = 2*tsteps

.half:
    mov  $1, %r8
.loo_i:
    # rax = src + (i*n + 1)*n*8 = src + i*r15 + r11   (line (i, j=1))
    mov  %r8, %rax
    imul %r15, %rax
    add  %rdx, %rax
    add  %r11, %rax
    mov  %r8, %r14
    imul %r15, %r14
    add  %rcx, %r14
    add  %r11, %r14
    mov  $1, %r9
.loo_j:
    mov  %rax, %rbx
    sub  %r15, %rbx            # line (i-1, j)
    lea  (%rax,%r15), %rbp     # line (i+1, j)
    mov  %rax, %r12
    sub  %r11, %r12            # line (i, j-1)
    lea  (%rax,%r11), %r13     # line (i, j+1)

    mov  $1, %r10
.vk:
    cmp  (%rsp), %r10
    jae  .sc
    # c = A[i][j][k..k+3]
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd %ymm0, %ymm0, %ymm2          # 2c
    # d_i = A[i+1] - 2c + A[i-1]
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd %ymm2, %ymm1, %ymm1
    vaddpd (%rbx,%r10,8), %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    # d_j = A[i][j+1] - 2c + A[i][j-1]
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd %ymm2, %ymm3, %ymm3
    vaddpd (%r12,%r10,8), %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    # d_k = A[i][j][k+1] - 2c + A[i][j][k-1]
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd %ymm2, %ymm4, %ymm4
    vaddpd -8(%rax,%r10,8), %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    # result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)
    add  $4, %r10
    jmp  .vk
.sc:
    cmp  8(%rsp), %r10
    jae  .kend
    # same formula, in the same order, for one element
    vmovsd (%rax,%r10,8), %xmm0          # c
    vaddsd %xmm0, %xmm0, %xmm2           # 2c
    vmovsd (%rbp,%r10,8), %xmm1
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd (%rbx,%r10,8), %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd (%r13,%r10,8), %xmm3
    vsubsd %xmm2, %xmm3, %xmm3
    vaddsd (%r12,%r10,8), %xmm3, %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd 8(%rax,%r10,8), %xmm4
    vsubsd %xmm2, %xmm4, %xmm4
    vaddsd -8(%rax,%r10,8), %xmm4, %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r10,8)
    inc  %r10
    jmp  .sc
.kend:
    add  %r11, %rax
    add  %r11, %r14
    inc  %r9
    lea  -1(%rsi), %rbp         # n-1; continue while j < n-1
    cmp  %rbp, %r9
    jl   .loo_j
    inc  %r8
    lea  -1(%rsi), %rbp         # continue while i < n-1
    cmp  %rbp, %r8
    jl   .loo_i

    # swap source and destination
    mov  %rdx, %rax
    mov  %rcx, %rdx
    mov  %rax, %rcx
    dec  %rdi
    jnz  .half

    vzeroupper
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.LC0:
    .rept 8
    .double 0.125
    .endr
