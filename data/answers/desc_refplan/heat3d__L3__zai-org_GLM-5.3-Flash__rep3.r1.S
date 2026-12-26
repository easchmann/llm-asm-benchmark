# heat3d: 3-D 7-point stencil Jacobi sweep
# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V AMD64, AVX (no AVX-512)

    .text
    .globl heat3d
    .type heat3d, @function

# Register map
#   rdi = 2*tsteps (half-step counter, counts down)
#   rdx = source base, rcx = destination base (xchg after every half-step)
#   rsi = 8*n (line stride in j)
#   r15 = 8*n*n (plane stride in i)
#   r8  = i, r9 = j, r10 = k
#   r11 = vector-k end bound: 1 + ((n - 2) & -4)
#   rax = source line (i,j,0), r14 = destination line (i,j,0)
#   rbx = line (i-1,j), rbp = line (i+1,j)
#   r12 = line (i,j-1), r13 = line (i,j+1)
#   (%rsp) = n-1 (loop bound for i, j, scalar k)
#   ymm15 = 0.125 broadcast; ymm0-ymm5 temporaries

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    # (%rsp) = n - 1
    lea  -1(%rsi), %rax
    mov  %rax, (%rsp)

    # r15 = 8*n*n
    mov  %rsi, %rax
    imul %rsi, %rax
    shl  $3, %rax
    mov  %rax, %r15

    # r11 = 1 + ((n-2) & ~3)
    lea  -2(%rsi), %rax
    and  $-4, %rax
    lea  1(%rax), %r11

    # rsi = 8*n
    shl  $3, %rsi

    # rdi = 2*tsteps half-steps (A->B, then B->A, ...)
    lea  (%rdi,%rdi), %rdi

    # ymm15 = 0.125
    vbroadcastsd .Lc125(%rip), %ymm15

.Lhalf_loop:
    mov  $1, %r8
.Li_loop:
    # rax = src base of line (i, 0)
    mov  %r8, %rax
    imul %r15, %rax
    add  %rdx, %rax
    # r14 = dst base of line (i, 0)
    mov  %r8, %r14
    imul %r15, %r14
    add  %rcx, %r14

    mov  $1, %r9
.Lj_loop:
    # advance to line (i, j); rax/r14 held line j-1 (j=0 on entry)
    add  %rsi, %rax
    add  %rsi, %r14
    # rbx = line (i-1, j), rbp = line (i+1, j)
    mov  %rax, %rbx
    sub  %r15, %rbx
    mov  %rax, %rbp
    add  %r15, %rbp
    # r12 = line (i, j-1), r13 = line (i, j+1)
    mov  %rax, %r12
    sub  %rsi, %r12
    mov  %rax, %r13
    add  %rsi, %r13

    # ---- vector part over k ----
    mov  $1, %r10
    jmp  .Lvec_check
.Lvec_loop:
    vmovupd (%rax,%r10,8), %ymm0            # c, elements k..k+3
    vaddpd  %ymm0, %ymm0, %ymm5             # 2c
    vmovupd (%rbp,%r10,8), %ymm1            # A[i+1][j][k..k+3]
    vsubpd  %ymm5, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm2            # A[i-1][j][k..k+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1            # 0.125 * d_i
    vaddpd  %ymm0, %ymm0, %ymm5
    vmovupd (%r13,%r10,8), %ymm2            # A[i][j+1][k..k+3]
    vsubpd  %ymm5, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm3            # A[i][j-1][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2            # 0.125 * d_j
    vaddpd  %ymm0, %ymm0, %ymm5
    vmovupd 8(%rax,%r10,8), %ymm3           # A[i][j][k+1..k+4]  (right k-neighbour)
    vsubpd  %ymm5, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4          # A[i][j][k-1..k+2]  (left k-neighbour)
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3            # 0.125 * d_k
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)
    add  $4, %r10
.Lvec_check:
    cmp  %r11, %r10
    jl   .Lvec_loop

    # ---- scalar part over k ----
    jmp  .Lsca_check
.Lsca_loop:
    vmovsd (%rax,%r10,8), %xmm0             # c
    vaddsd  %xmm0, %xmm0, %xmm5
    vmovsd (%rbp,%r10,8), %xmm1             # A[i+1][j][k]
    vsubsd  %xmm5, %xmm1, %xmm1
    vmovsd (%rbx,%r10,8), %xmm2             # A[i-1][j][k]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm5
    vmovsd (%r13,%r10,8), %xmm2             # A[i][j+1][k]
    vsubsd  %xmm5, %xmm2, %xmm2
    vmovsd (%r12,%r10,8), %xmm3             # A[i][j-1][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm0, %xmm5
    vmovsd 8(%rax,%r10,8), %xmm3            # A[i][j][k+1]
    vsubsd  %xmm5, %xmm3, %xmm3
    vmovsd -8(%rax,%r10,8), %xmm4           # A[i][j][k-1]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r10,8)
    inc  %r10
.Lsca_check:
    cmpq %r10, (%rsp)                       # continue while k < n-1
    jg   .Lsca_loop

    inc  %r9
    cmpq %r9, (%rsp)                        # continue while j < n-1
    jg   .Lj_loop
    inc  %r8
    cmpq %r8, (%rsp)                        # continue while i < n-1
    jg   .Li_loop

    # swap source and destination for the next half-step
    xchg %rdx, %rcx
    dec  %rdi
    jnz  .Lhalf_loop

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
