# heat3d -- 3D 7-point heat stencil, GNU assembler, AT&T syntax, x86-64 SysV.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Per interior point (1<=i,j,k<=n-2), evaluated in exactly the order of the
# C expression (so results are bit-identical to the scalar C reference):
#
#   t = 0.125*((A[i+1]-2c)+A[i-1]) -> acc = c + t   (i-dimension)
#   t = 0.125*((A[j+1]-2c)+A[j-1]) -> acc = acc + t (j-dimension)
#   t = 0.125*((A[k+1]-2c)+A[k-1]) -> acc = acc + t (k-dimension)
#   dst[c] = acc ;  c = A[i][j][k]
#
# 2*c and *0.125 are exact (powers of two), so only the additions round,
# exactly as in the reference expression c + t1 + t2 + t3
# (left-associative: ((c+t1)+t2)+t3).
#
# The k-loop is vectorized with AVX (4 doubles per iteration); the
# remainder k values are handled with scalar SSE/AVX scalar ops.  Each
# phase uses the same op sequence per point whether vectorized or not.
#
# Register usage:
#   r8  = 8n            r9  = 8n^2        r10 = 8n-8n^2   r11 = 8n+8n^2
#   r12 = phase count   r13 = n
#   r14 = src row base (q), rbp = dst row base, rax/rbx = running k pointers
#   Stack: [rsp] = current dst base, [rsp+8] = current src base (swapped)

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdx                 # A
    push %rcx                 # B

    mov  %rsi, %r13           # r13 = n
    lea  (%rdi,%rdi), %r12    # r12 = 2*tsteps phases
    mov  %rsi, %r8
    shl  $3, %r8              # r8 = 8n
    mov  %r8, %r9
    imul %rsi, %r9            # r9 = 8n^2
    mov  %r8, %r10
    sub  %r9, %r10            # r10 = 8n - 8n^2   (offset of A[i-1][j][k] from q)
    mov  %r8, %r11
    add  %r9, %r11            # r11 = 8n + 8n^2   (offset of A[i+1][j][k] from q)
    vbroadcastsd .LC0(%rip), %ymm0   # ymm0/xmm0 = 0.125

.Lphase:
    mov  8(%rsp), %rax        # rax = current src base
    mov  (%rsp), %rbx         # rbx = current dst base
    mov  %rbx, 8(%rsp)        # swap slots: next phase src = current dst
    mov  %rax, (%rsp)         #              next phase dst = current src
    lea  (%rax,%r9), %r14
    add  $8, %r14             # r14 = src q(1,1) = src + 8n^2 + 8
    lea  (%rbx,%r9), %rbp
    add  $8, %rbp             # rbp = dst q(1,1)
    mov  %r13, %rsi
    sub  $2, %rsi             # i-loop count = n-2
.Li:
    mov  %r13, %rdi
    sub  $2, %rdi             # j-loop count = n-2
.Lj:
    mov  %r14, %rax           # rax = src q (points at A[i][j-1][k])
    mov  %rbp, %rbx           # rbx = dst q
    lea  -2(%r13), %rdx
    mov  %rdx, %rcx
    shr  $2, %rdx             # rdx = vector iteration count = (n-2)/4
    and  $3, %rcx             # rcx = scalar remainder count
    test %rdx, %rdx
    je   2f
1:
    vmovupd (%rax,%r8), %ymm1            # c      = A[i][j][k .. k+3]
    vaddpd  %ymm1, %ymm1, %ymm7          # 2c     (exact)
    vmovupd (%rax,%r11), %ymm2           # A[i+1]
    vsubpd  %ymm7, %ymm2, %ymm2          # A[i+1] - 2c
    vaddpd  (%rax,%r10), %ymm2, %ymm2    #          + A[i-1]
    vmulpd  %ymm0, %ymm2, %ymm2          # *0.125
    vmovapd %ymm1, %ymm6                 # acc = c
    vaddpd  %ymm2, %ymm6, %ymm6          # acc += t_i
    vmovupd (%rax,%r8,2), %ymm4          # A[j+1]
    vsubpd  %ymm7, %ymm4, %ymm4
    vaddpd  (%rax), %ymm4, %ymm4         # + A[j-1]
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6          # acc += t_j
    vmovupd 8(%rax,%r8), %ymm5           # A[k+1]
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  -8(%rax,%r8), %ymm5, %ymm5   # + A[k-1]
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6          # acc += t_k
    vmovupd %ymm6, (%rbx,%r8)            # store 4 results to dst
    add  $32, %rax
    add  $32, %rbx
    dec  %rdx
    jne  1b
2:
    test %rcx, %rcx
    je   4f
3:
    vmovsd  (%rax,%r8), %xmm1            # c
    vaddsd  %xmm1, %xmm1, %xmm7          # 2c
    vmovsd  (%rax,%r11), %xmm2           # A[i+1]
    vsubsd  %xmm7, %xmm2, %xmm2
    vaddsd  (%rax,%r10), %xmm2, %xmm2    # + A[i-1]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm1, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6          # acc = c + t_i
    vmovsd  (%rax,%r8,2), %xmm4          # A[j+1]
    vsubsd  %xmm7, %xmm4, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4         # + A[j-1]
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6          # + t_j
    vmovsd  8(%rax,%r8), %xmm5           # A[k+1]
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  -8(%rax,%r8), %xmm5, %xmm5   # + A[k-1]
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6          # + t_k
    vmovsd  %xmm6, (%rbx,%r8)            # store 1 result to dst
    add  $8, %rax
    add  $8, %rbx
    dec  %rcx
    jne  3b
4:
    add  %r8, %r14             # advance row base to next j
    add  %r8, %rbp
    dec  %rdi
    jne  .Lj
    add  %r8, %r14             # advance past boundary rows to next i
    add  %r8, %r14
    add  %r8, %rbp
    add  %r8, %rbp
    dec  %rsi
    jne  .Li
    dec  %r12
    jne  .Lphase

    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125
