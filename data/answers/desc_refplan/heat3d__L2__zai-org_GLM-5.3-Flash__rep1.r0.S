# void heat3d(long tsteps, long n, double *A, double *B)
#
# Explicit 3-D heat equation stencil.  tsteps full steps, each full step is two
# half-steps (A -> B, then B -> A with the source/destination pointers swapped).
# Only interior elements 1 <= i,j,k <= n-2 are written.
#
# GNU assembler, AT&T syntax, System V x86-64.  Uses AVX (256-bit), no AVX-512.

    .text
    .globl heat3d
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp                  # (%rsp) = half-step counter, 8(%rsp) = vector limit

    # half-step counter = 2 * tsteps, kept on the stack
    add  %rdi, %rdi
    mov  %rdi, (%rsp)

    # last arg registers used as persistent state:
    #   rdi = n - 1 (upper bound of interior indices)
    #   rsi = n
    #   rdx = source array base (swapped with rcx after each half-step)
    #   rcx = destination array base
    lea  -1(%rsi), %rdi

    # r15 = 8 * n * n   (bytes per i-plane)
    mov  %rsi, %r15
    imul %rsi, %r15
    shl  $3, %r15

    # r11 = 1 + ((n - 2) & -4) : end of the vector part along k, saved on stack
    lea  -2(%rsi), %r11
    and  $-4, %r11
    add  $1, %r11
    mov  %r11, 8(%rsp)

    # ymm15 = 0.125 broadcast
    vmovapd .LC0(%rip), %ymm15

.Lhalf:
    mov  $1, %r8                    # r8 = i
.Lrow:
    mov  $1, %r9                    # r9 = j
.Lcol:
    # r11 = limit of the vector part along k
    mov  8(%rsp), %r11

    # rax = source line (i, j, 0) = rdx + 8 * ((i*n + j)*n)
    mov  %r8, %rax
    imul %r15, %rax                 # 8 * i * n * n
    mov  %r9, %rbp
    imul %rsi, %rbp                 # j * n
    shl  $3, %rbp                   # 8 * j * n
    add  %rbp, %rax
    add  %rdx, %rax                 # source line
    # r14 = destination line at the same offset
    mov  %rax, %r14
    sub  %rdx, %r14
    add  %rcx, %r14                 # destination line
    # neighbour lines
    mov  %rax, %rbx
    sub  %r15, %rbx                 # rbx = line i-1
    mov  %rsi, %rbp
    shl  $3, %rbp                   # 8 * n
    mov  %rax, %r12
    sub  %rbp, %r12                 # r12 = line j-1
    lea  (%rax,%rbp), %r13          # r13 = line j+1
    lea  (%rax,%r15), %rbp          # rbp = line i+1

    # ---------------- vector part: k = 1, 5, 9, ... while k < r11 ------------
    mov  $1, %r10                   # r10 = k
    cmp  %r11, %r10
    jae  .Lscalar
.Lvec:
    vmovups (%rax,%r10,8), %ymm0    # c
    vaddpd  %ymm0, %ymm0, %ymm1     # 2c
    vmovups (%rbp,%r10,8), %ymm2    # A(i+1,j,k)
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2    # d_i
    vmovups (%r13,%r10,8), %ymm3    # A(i,j+1,k)
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3    # d_j
    vmovups 8(%rax,%r10,8), %ymm4   # A(i,j,k+1)
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4  # d_k
    vaddpd  %ymm3, %ymm2, %ymm5     # d_i + d_j
    vaddpd  %ymm4, %ymm5, %ymm5     #        + d_k
    vmulpd  %ymm15, %ymm5, %ymm5    # * 0.125
    vaddpd  %ymm0, %ymm5, %ymm5     # + c
    vmovups %ymm5, (%r14,%r10,8)
    add  $4, %r10
    cmp  %r11, %r10
    jb   .Lvec

    # ---------------- scalar part: k while k < n - 1 -------------------------
.Lscalar:
    cmp  %rdi, %r10                 # rdi = n - 1
    jae  .Lnextj
.Lscl:
    vmovsd  (%rax,%r10,8), %xmm0    # c
    vaddsd  %xmm0, %xmm0, %xmm1     # 2c
    vmovsd  (%rbp,%r10,8), %xmm2    # A(i+1,j,k)
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2    # d_i
    vmovsd  (%r13,%r10,8), %xmm3    # A(i,j+1,k)
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3    # d_j
    vmovsd  8(%rax,%r10,8), %xmm4   # A(i,j,k+1)
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4  # d_k
    vaddsd  %xmm3, %xmm2, %xmm5     # d_i + d_j
    vaddsd  %xmm4, %xmm5, %xmm5     #        + d_k
    vmulsd  %xmm15, %xmm5, %xmm5    # * 0.125
    vaddsd  %xmm0, %xmm5, %xmm5     # + c
    vmovsd  %xmm5, (%r14,%r10,8)
    inc  %r10
    cmp  %rdi, %r10
    jb   .Lscl

.Lnextj:
    inc  %r9
    cmp  %rdi, %r9                  # j < n - 1 ?
    jb   .Lcol
    inc  %r8
    cmp  %rdi, %r8                  # i < n - 1 ?
    jb   .Lrow

    # swap source and destination for the next half-step
    xchg %rdx, %rcx
    decq (%rsp)
    jnz  .Lhalf

    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125
